import 'dart:async';
import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/api/dify_stream.dart';
import 'package:dongjeon/screens/analysis/analysis_screen.dart';
import 'package:dongjeon/screens/analysis/app_name_form.dart';
import 'package:dongjeon/screens/analysis/failure_guide.dart';
import 'package:dongjeon/screens/analysis/loading_step.dart';
import 'package:dongjeon/screens/analysis/result_screen.dart';
import 'package:dongjeon/screens/analysis/summary_tab.dart';
import 'package:dongjeon/screens/home/inspect_card.dart';
import 'package:dongjeon/screens/home/inspect_request.dart';
import 'package:dongjeon/theme/app_colors.dart';
import 'package:dongjeon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 테스트에서 이벤트를 직접 하나씩 보내요.
class ManualService implements AnalysisService {
  final runs = <StreamController<AnalysisEvent>>[];
  var cancelled = 0;

  @override
  Stream<AnalysisEvent> analyze(AnalysisInput input) {
    final controller = StreamController<AnalysisEvent>(
      sync: true,
      onCancel: () => cancelled++,
    );
    runs.add(controller);
    return controller.stream;
  }

  void send(AnalysisEvent event) => runs.last.add(event);
}

final _ok = DifyEventInterpreter.parseResult(
  File('assets/mock/result_ok.json').readAsStringSync(),
);

AnalysisFailed _failed([
  AnalysisFailureKind kind = AnalysisFailureKind.network,
]) => AnalysisFailed(AnalysisError(kind: kind, message: '연결이 끊겼어요.'));

/// 결과 화면에서 이름을 넣은 기록 (T45)
final renamed = <(String, String, AppCategory)>[];

Future<(ManualService, List<AnalysisResult>)> open(
  WidgetTester tester, {
  Size size = const Size(402, 874),
  bool saveFails = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final service = ManualService();
  final saved = <AnalysisResult>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AnalysisScreen(
                input: const PastedTextInput('약관'),
                service: service,
                saveRecord: (result) async {
                  if (saveFails) throw StateError('저장 공간 없음');
                  saved.add(result);
                  return 'record-${saved.length}';
                },
                renameRecord: (id, name, category) async =>
                    renamed.add((id, name, category)),
              ),
            ),
          ),
          child: const Text('열기'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('열기'));
  // 스피너가 계속 돌아서 pumpAndSettle은 쓰지 않아요.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return (service, saved);
}

List<bool> checks(WidgetTester tester) => [
  for (final step in tester.widgetList<LoadingStep>(find.byType(LoadingStep)))
    step.done,
];

void main() {
  testWidgets('진행 이벤트에 맞춰 체크가 하나씩 켜지고, 저장한 뒤 결과로 가요', (tester) async {
    final (service, saved) = await open(tester);
    expect(find.text(AnalysisScreen.title), findsOneWidget);
    expect(checks(tester), [false, false, false, false]);

    for (final stage in AnalysisStage.values) {
      service.send(AnalysisProgress(stage));
      await tester.pump();
      expect(checks(tester), [for (var i = 1; i <= 4; i++) i < stage.number]);
      expect(find.text('4단계 중 ${stage.number}단계'), findsOneWidget);
      final current = tester
          .widgetList<LoadingStep>(find.byType(LoadingStep))
          .where((step) => step.current);
      expect(current.single.message, stage.message);
    }

    service.send(_ok);
    await tester.pump();
    expect(checks(tester), [true, true, true, true]);
    expect(saved, hasLength(1));
    expect(find.byType(ResultScreen), findsNothing);

    await tester.pump(AnalysisScreen.doneHold);
    await tester.pumpAndSettle();
    expect(find.byType(ResultScreen), findsOneWidget);
    expect(find.byType(AnalysisScreen), findsNothing);
    expect(saved, hasLength(1));
  });

  testWidgets('단계가 시작될 때 상자 색이 서서히 바뀌어요', (tester) async {
    final (service, _) = await open(tester);
    Color boxColor() {
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byKey(const ValueKey('loading-step-2')),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      return (box.decoration as BoxDecoration).color!;
    }

    expect(boxColor(), AppColors.loadingStepOff);
    service.send(const AnalysisProgress(AnalysisStage.extracting));
    await tester.pump();
    await tester.pump(LoadingStep.fadeDuration ~/ 2);
    expect(boxColor().a, greaterThan(AppColors.loadingStepOff.a));
    expect(boxColor().a, lessThan(AppColors.surface.a));
    await tester.pump(LoadingStep.fadeDuration);
    expect(boxColor(), AppColors.surface);
  });

  testWidgets('이름을 못 찾은 결과는 이름을 넣으면 그 기록을 고쳐요 (T45)', (tester) async {
    renamed.clear();
    final (service, _) = await open(tester);
    final unnamed = AnalysisResult.fromJson({
      ...(_ok as AnalysisCompleted).result.json,
      'app_name': null,
      'category': 'etc',
    });
    service.send(AnalysisCompleted(unnamed));
    await tester.pump(AnalysisScreen.doneHold);
    await tester.pumpAndSettle();
    expect(find.text(AppNameForm.title), findsOneWidget);
    expect(find.textContaining(SummaryTab.unnamedCaption), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('app-name')), ' 토끼톡 ');
    await tester.tap(find.text('SNS'));
    await tester.pump();
    await tester.ensureVisible(find.text(AppNameForm.saveLabel));
    await tester.tap(find.text(AppNameForm.saveLabel));
    await tester.pumpAndSettle();
    expect(renamed, [('record-1', '토끼톡', AppCategory.sns)]);
    expect(find.text(AppNameForm.title), findsNothing);
    expect(find.textContaining('SNS · '), findsOneWidget);
  });

  testWidgets('"나중에"를 누르면 이름 입력을 숨겨요', (tester) async {
    renamed.clear();
    final (service, _) = await open(tester);
    service.send(
      AnalysisCompleted(
        AnalysisResult.fromJson({
          ...(_ok as AnalysisCompleted).result.json,
          'app_name': null,
        }),
      ),
    );
    await tester.pump(AnalysisScreen.doneHold);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(AppNameForm.laterLabel));
    await tester.tap(find.text(AppNameForm.laterLabel));
    await tester.pumpAndSettle();
    expect(find.text(AppNameForm.title), findsNothing);
    expect(renamed, isEmpty);
  });

  testWidgets('이름이 있는 결과에는 이름 입력이 나오지 않아요', (tester) async {
    final (service, _) = await open(tester);
    service.send(_ok);
    await tester.pump(AnalysisScreen.doneHold);
    await tester.pumpAndSettle();
    expect(find.text(AppNameForm.title), findsNothing);
  });

  testWidgets('기록 저장에 실패해도 결과는 보여줘요', (tester) async {
    final (service, _) = await open(tester, saveFails: true);
    service.send(_ok);
    await tester.pump();
    expect(tester.takeException(), isA<StateError>());
    await tester.pump(AnalysisScreen.doneHold);
    await tester.pumpAndSettle();
    expect(find.byType(ResultScreen), findsOneWidget);
  });

  testWidgets('20초가 지나면 오래 걸린다고 알려요', (tester) async {
    final (service, _) = await open(tester);
    await tester.pump(const Duration(seconds: 19));
    expect(find.text(AnalysisScreen.slowTitle), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(AnalysisScreen.slowTitle), findsOneWidget);
    expect(tester.takeException(), isNull);

    service.send(_failed());
    await tester.pumpAndSettle();
    expect(find.text(AnalysisScreen.slowTitle), findsNothing);
  });

  testWidgets('오래 걸릴 때만 취소할 수 있고, 누르면 분석을 끊고 돌아가요', (tester) async {
    // 테스트 글꼴은 실제보다 넓어서 안내가 한 줄씩 들어가게 줄여요.
    tester.platformDispatcher.textScaleFactorTestValue = 0.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final (service, saved) = await open(tester);
    final stepTop = tester.getTopLeft(find.byType(LoadingStep).first);
    expect(find.text(AnalysisScreen.cancelLabel).hitTestable(), findsNothing);

    await tester.pump(AnalysisScreen.slowAfter);
    expect(
      tester.getTopLeft(find.byType(LoadingStep).first),
      stepTop,
      reason: '안내가 나타나도 단계가 밀리지 않아요',
    );
    await tester.tap(find.text(AnalysisScreen.cancelLabel));
    await tester.pumpAndSettle();
    expect(find.byType(AnalysisScreen), findsNothing);
    expect(service.cancelled, 1);
    expect(saved, isEmpty);
  });

  testWidgets('글자를 못 읽으면 해결 방법과 다른 입력으로 가는 버튼을 보여줘요', (tester) async {
    addTearDown(() => inspectRequests.value = null);
    final (service, _) = await open(tester);
    service.send(
      AnalysisFailed(
        AnalysisError(
          kind: AnalysisFailureKind.result,
          code: AnalysisErrorCode.unreadable,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(FailureGuide.unreadableTitle), findsOneWidget);
    expect(find.text('이렇게 해 보세요'), findsOneWidget);
    expect(find.textContaining('확대해서'), findsNothing);
    expect(find.text('다시 시도'), findsNothing);

    await tester.tap(find.text('링크로 넣기'));
    await tester.pumpAndSettle();
    expect(find.byType(AnalysisScreen), findsNothing);
    expect(inspectRequests.value?.tab, InspectTab.link);
  });

  test('실패 이유마다 할 수 있는 일이 있고, 동전 버튼 안내는 쓸 수 있을 때만', () {
    for (final code in AnalysisErrorCode.values) {
      final error = AnalysisError(kind: AnalysisFailureKind.result, code: code);
      final web = FailureGuide.of(error, canRecord: false);
      expect(web.actions, isNotEmpty);
      expect(web.tips.join(), isNot(contains('동전 버튼')), reason: code.code);
    }
    final unreadable = AnalysisError(
      kind: AnalysisFailureKind.result,
      code: AnalysisErrorCode.unreadable,
    );
    expect(
      FailureGuide.of(unreadable, canRecord: true).tips.join(),
      contains('동전 버튼'),
    );
  });

  testWidgets('실패하면 다시 시도할 수 있고, 처음 단계부터 다시 시작해요', (tester) async {
    final (service, saved) = await open(tester);
    service.send(const AnalysisProgress(AnalysisStage.judging));
    await tester.pump(AnalysisScreen.slowAfter);
    service.send(_failed());
    await tester.pumpAndSettle();
    expect(find.text('연결이 끊겼어요.'), findsOneWidget);
    expect(find.text(FailureGuide.defaultTitle), findsOneWidget);
    expect(find.byType(LoadingStep), findsNothing);
    expect(saved, isEmpty);

    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    expect(service.runs, hasLength(2));
    expect(service.cancelled, 1);
    expect(checks(tester), [false, false, false, false]);
    expect(find.text(AnalysisScreen.slowTitle), findsNothing);
  });

  for (final kind in [
    AnalysisFailureKind.config,
    AnalysisFailureKind.unsupportedVersion,
  ]) {
    testWidgets('${kind.name} 실패는 돌아가기만 보여줘요', (tester) async {
      final (service, _) = await open(tester);
      service.send(_failed(kind));
      await tester.pumpAndSettle();
      expect(find.text('다시 시도'), findsNothing);
      await tester.tap(find.text('돌아가기'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalysisScreen), findsNothing);
    });
  }

  testWidgets('뒤로가기를 누르면 분석을 끊어요', (tester) async {
    final (service, saved) = await open(tester);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(AnalysisScreen), findsNothing);
    expect(service.cancelled, 1);
    expect(saved, isEmpty);
  });

  testWidgets('결과로 넘어가기 직전에 나가면 결과를 띄우지 않아요', (tester) async {
    final (service, _) = await open(tester);
    service.send(_ok);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(ResultScreen), findsNothing);
    expect(find.text('열기'), findsOneWidget);
  });

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(360, 640), 1.5),
    (const Size(1200, 800), 1.0),
  ]) {
    testWidgets('${size.width.toInt()} 폭, 글자 $scale배에서도 깨지지 않아요', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final (service, _) = await open(tester, size: size);
      await tester.pump(AnalysisScreen.slowAfter);
      expect(tester.takeException(), isNull);
      service.send(_failed());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('돌아가기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('돌아가기'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalysisScreen), findsNothing);
    });
  }
}
