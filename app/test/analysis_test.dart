import 'dart:async';
import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/api/dify_stream.dart';
import 'package:dongjeon/screens/analysis/analysis_screen.dart';
import 'package:dongjeon/screens/analysis/loading_step.dart';
import 'package:dongjeon/screens/analysis/result_screen.dart';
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
                },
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

  testWidgets('체크가 켜질 때 상자 색이 서서히 바뀌어요', (tester) async {
    final (service, _) = await open(tester);
    Color boxColor() {
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byKey(const ValueKey('loading-step-1')),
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
    expect(find.text(AnalysisScreen.slowNotice), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(AnalysisScreen.slowNotice), findsOneWidget);
    expect(tester.takeException(), isNull);

    service.send(_failed());
    await tester.pumpAndSettle();
    expect(find.text(AnalysisScreen.slowNotice), findsNothing);
  });

  testWidgets('실패하면 다시 시도할 수 있고, 처음 단계부터 다시 시작해요', (tester) async {
    final (service, saved) = await open(tester);
    service.send(const AnalysisProgress(AnalysisStage.judging));
    await tester.pump(AnalysisScreen.slowAfter);
    service.send(_failed());
    await tester.pumpAndSettle();
    expect(find.text('연결이 끊겼어요.'), findsOneWidget);
    expect(find.text(AnalysisScreen.errorTitle), findsOneWidget);
    expect(find.byType(LoadingStep), findsNothing);
    expect(saved, isEmpty);

    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    expect(service.runs, hasLength(2));
    expect(service.cancelled, 1);
    expect(checks(tester), [false, false, false, false]);
    expect(find.text(AnalysisScreen.slowNotice), findsNothing);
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
