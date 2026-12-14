import 'dart:convert';
import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/api/mock_analysis_service.dart';
import 'package:dongjeon/screens/analysis/analysis_screen.dart';
import 'package:dongjeon/screens/analysis/result_screen.dart';
import 'package:dongjeon/screens/home/home_texts.dart';
import 'package:dongjeon/screens/home/input_validation.dart';
import 'package:dongjeon/screens/home/inspect_card.dart';
import 'package:dongjeon/screens/home/inspect_request.dart';
import 'package:dongjeon/screens/home_screen.dart';
import 'package:dongjeon/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FileBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) =>
      SynchronousFuture(ByteData.sublistView(File(key).readAsBytesSync()));

  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      SynchronousFuture(File(key).readAsStringSync());
}

/// 받은 입력을 적어 두고 목업 서비스에 넘겨요.
class RecordingService implements AnalysisService {
  RecordingService(this.scenario);

  final MockScenario scenario;
  final inputs = <AnalysisInput>[];

  @override
  Stream<AnalysisEvent> analyze(AnalysisInput input) {
    inputs.add(input);
    return MockAnalysisService(
      scenario: scenario,
      stepDelay: const Duration(milliseconds: 100),
      bundle: _FileBundle(),
    ).analyze(input);
  }
}

/// 1×1 PNG
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA'
  'WjR9awAAAABJRU5ErkJggg==',
);

UploadFile _file(String name) => UploadFile(bytes: _png, filename: name);

Future<RecordingService> pumpHome(
  WidgetTester tester, {
  MockScenario scenario = MockScenario.ok,
  List<UploadFile> picked = const [],
  Size size = const Size(402, 874),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final service = RecordingService(scenario);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: HomeScreen(
          createService: () => service,
          pickMedia: () async => picked,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return service;
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
}

/// 로딩 화면을 지나 결과 화면까지 가는지 확인해요.
Future<void> expectLoadingThenResult(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 50));
  expect(find.byType(AnalysisScreen), findsOneWidget);
  expect(find.text(AnalysisScreen.title), findsOneWidget);
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.pumpAndSettle();
  expect(find.byType(ResultScreen), findsOneWidget);
  expect(find.byType(AnalysisScreen), findsNothing);
  expect(find.text('쇼핑 · 2026.11.27'), findsOneWidget);
  expect(find.textContaining('법률 자문'), findsOneWidget);
}

bool startEnabled(
  WidgetTester tester, [
  String label = InspectCard.startLabel,
]) =>
    tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, label))
        .onPressed !=
    null;

void main() {
  group('입력 방식마다 로딩 → 결과', () {
    testWidgets('파일 첨부: 고른 캡처를 순서대로 보내요', (tester) async {
      final service = await pumpHome(
        tester,
        picked: [_file('a.png'), _file('b.png')],
      );
      expect(find.text(InspectCard.captureNotice), findsOneWidget);
      expect(startEnabled(tester), isFalse);

      await tapVisible(tester, find.text('업로드 파일 선택'));
      await tester.pumpAndSettle();
      expect(find.text('a.png'), findsOneWidget);
      expect(find.text('b.png'), findsOneWidget);
      // 고르기만 해서는 분석을 시작하지 않아요.
      expect(service.inputs, isEmpty);

      await tapVisible(tester, find.text(InspectCard.fileStartLabel(2)));
      await expectLoadingThenResult(tester);
      final input = service.inputs.single as ImagesInput;
      expect(input.images.map((f) => f.filename), ['a.png', 'b.png']);
    });

    testWidgets('파일 첨부: 영상 하나는 영상 입력이에요', (tester) async {
      final service = await pumpHome(tester, picked: [_file('rec.mp4')]);
      await tapVisible(tester, find.text('업로드 파일 선택'));
      await tester.pumpAndSettle();
      expect(find.textContaining('영상 · '), findsOneWidget);
      await tapVisible(tester, find.text(InspectCard.fileStartLabel(1)));
      await expectLoadingThenResult(tester);
      expect(service.inputs.single, isA<VideoInput>());
    });

    testWidgets('웹(영상 받지 않음): 영상을 고르면 안내하고 분석하지 않아요 (T31)', (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final started = <AnalysisInput>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: InspectCard(
                onStart: started.add,
                pickMedia: () async => [_file('rec.mp4')],
                allowVideo: false,
              ),
            ),
          ),
        ),
      );
      expect(find.text(InspectCard.uploadHintWeb), findsOneWidget);
      await tapVisible(tester, find.text('업로드 파일 선택'));
      await tester.pumpAndSettle();
      expect(find.text(videoNotOnWeb), findsOneWidget);
      expect(startEnabled(tester), isFalse);
      expect(started, isEmpty);
    });

    testWidgets('링크: 형식이 맞을 때만 분석해요', (tester) async {
      final service = await pumpHome(tester);
      await tapVisible(tester, find.byKey(const ValueKey('inspect-tab-link')));
      await tester.pumpAndSettle();
      expect(startEnabled(tester), isFalse);

      final field = find.byKey(const ValueKey('inspect-link'));
      await tester.enterText(field, '그냥 글자');
      await tester.pump();
      await tapVisible(tester, find.text(InspectCard.startLabel));
      await tester.pumpAndSettle();
      expect(find.textContaining('링크 모양이 아니에요'), findsOneWidget);
      expect(service.inputs, isEmpty);

      await tester.enterText(field, ' example.com/privacy ');
      await tester.pump();
      expect(find.textContaining('링크 모양이 아니에요'), findsNothing);
      await tapVisible(tester, find.text(InspectCard.startLabel));
      await expectLoadingThenResult(tester);
      expect(
        (service.inputs.single as UrlInput).url,
        'https://example.com/privacy',
      );
    });

    testWidgets('텍스트: 여러 줄을 그대로 보내요', (tester) async {
      final service = await pumpHome(tester);
      await tapVisible(tester, find.byKey(const ValueKey('inspect-tab-text')));
      await tester.pumpAndSettle();
      expect(find.text(InspectCard.pasteNotice), findsOneWidget);
      expect(startEnabled(tester), isFalse);

      await tester.enterText(
        find.byKey(const ValueKey('inspect-text')),
        '제1조\n개인정보를 수집해요.',
      );
      await tester.pump();
      await tapVisible(tester, find.text(InspectCard.startLabel));
      await expectLoadingThenResult(tester);
      expect(
        (service.inputs.single as PastedTextInput).text,
        '제1조\n개인정보를 수집해요.',
      );
    });
  });

  testWidgets('분석이 실패하면 안내를 보여주고 홈으로 돌아올 수 있어요', (tester) async {
    await pumpHome(tester, scenario: MockScenario.error);
    await tapVisible(tester, find.byKey(const ValueKey('inspect-tab-text')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('inspect-text')), '글');
    await tester.pump();
    await tapVisible(tester, find.text(InspectCard.startLabel));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pumpAndSettle();
    final error =
        jsonDecode(File('assets/mock/result_error.json').readAsStringSync())
            as Map<String, dynamic>;
    final message = (error['error'] as Map)['message'] as String;
    expect(find.text(message.replaceAll('. ', '.\n')), findsOne);
    expect(find.byType(ResultScreen), findsNothing);

    // 링크 탭이 열리고, 입력한 글은 텍스트 탭에 남아 있어요.
    addTearDown(() => inspectRequests.value = null);
    await tester.tap(find.text('링크로 넣기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('inspect-link')), findsOneWidget);
    await tapVisible(tester, find.byKey(const ValueKey('inspect-tab-text')));
    await tester.pumpAndSettle();
    expect(find.text('글'), findsOneWidget);
  });

  group('파일 첨부 안내', () {
    testWidgets('영상과 사진을 같이 고르면 영상만 빨갛게 남기고 사진만 검사해요', (tester) async {
      final service = await pumpHome(
        tester,
        picked: [_file('a.png'), _file('rec.mp4'), _file('b.heic')],
      );
      await tapVisible(tester, find.text('업로드 파일 선택'));
      await tester.pumpAndSettle();
      expect(find.text(videoWithOthers), findsOneWidget);
      expect(find.text(unsupportedFile), findsOneWidget);
      await tapVisible(tester, find.text(InspectCard.fileStartLabel(1)));
      await expectLoadingThenResult(tester);
      final input = service.inputs.single as ImagesInput;
      expect(input.images.map((f) => f.filename), ['a.png']);
    });

    testWidgets('고르지 않고 닫으면 그대로예요', (tester) async {
      await pumpHome(tester);
      await tapVisible(tester, find.text('업로드 파일 선택'));
      await tester.pumpAndSettle();
      expect(find.text('업로드 파일 선택'), findsOneWidget);
      expect(startEnabled(tester), isFalse);
    });

    testWidgets('더 추가하면 뒤에 붙고, X로 빼면 개수가 바뀌어요', (tester) async {
      await pumpHome(tester, picked: [_file('a.png'), _file('b.png')]);
      await tapVisible(tester, find.text('업로드 파일 선택'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text(InspectCard.addMoreLabel));
      await tester.pumpAndSettle();
      expect(find.text(InspectCard.fileStartLabel(4)), findsOneWidget);
      await tapVisible(tester, find.byTooltip('a.png 빼기').first);
      await tester.pumpAndSettle();
      expect(find.text(InspectCard.fileStartLabel(3)), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await tapVisible(tester, find.byIcon(Icons.close).first);
        await tester.pumpAndSettle();
      }
      expect(find.text('업로드 파일 선택'), findsOneWidget);
    });

    test('파일 검사', () {
      List<String?> check(List<String> names, {bool allowVideo = true}) =>
          fileProblems([
            for (final n in names) _file(n),
          ], allowVideo: allowVideo);
      expect(check(['a.png', 'b.JPG']), [null, null]);
      expect(check(['rec.mov']), [null]);
      expect(check(['rec.mov'], allowVideo: false), [videoNotOnWeb]);
      expect(check(['a.heic', 'b.png']), [unsupportedFile, null]);
      expect(check(['a.mp4', 'b.mp4']), [null, videoWithOthers]);
      expect(check(['a.mp4', 'b.png']), [videoWithOthers, null]);
      final eleven = check([for (var i = 0; i < 11; i++) '$i.png']);
      expect(eleven.last, tooManyImages);
      expect(eleven.where((p) => p == null), hasLength(10));
      expect(
        fileProblems([UploadFile(bytes: Uint8List(0), filename: 'a.png')]),
        [emptyFile],
      );
      expect(fileSizeLabel(340 * 1024), '340KB');
      expect(fileSizeLabel(1258291), '1.2MB');
    });
  });

  testWidgets('링크: 붙여넣기를 누르면 복사한 주소가 들어가요', (tester) async {
    await pumpHome(tester);
    await tapVisible(tester, find.byKey(const ValueKey('inspect-tab-link')));
    await tester.pumpAndSettle();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? {'text': ' https://a.com/privacy '}
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tapVisible(tester, find.text(InspectCard.pasteLabel));
    await tester.pumpAndSettle();
    expect(find.text('https://a.com/privacy'), findsOneWidget);
    expect(startEnabled(tester), isTrue);
  });

  test('링크 형식 검사', () {
    expect(normalizeUrl('https://a.com/b?c=1'), 'https://a.com/b?c=1');
    expect(normalizeUrl('http://a.co.kr'), 'http://a.co.kr');
    expect(normalizeUrl('  a.com/privacy '), 'https://a.com/privacy');
    expect(normalizeUrl('https://한글.kr/약관'), isNotNull);
    for (final bad in [
      '',
      'abc',
      'a .com',
      'https://',
      'https://a.',
      'https://.com',
      'ftp://a.com',
      'javascript://a.com',
      'mailto:me@a.com',
      'https://google.com@evil.com',
    ]) {
      expect(normalizeUrl(bad), isNull, reason: bad);
    }
  });

  testWidgets('아코디언 10개를 펼치고 접을 수 있어요', (tester) async {
    Finder description(int index) =>
        find.text(homeFieldGuides[index].description.replaceAll('. ', '.\n'));

    await pumpHome(tester);
    expect(homeFieldGuides, hasLength(10));
    // 첫 항목만 펼쳐져 있어요.
    expect(description(0), findsOneWidget);
    expect(description(3), findsNothing);

    await tapVisible(tester, find.text('제3자 제공'));
    await tester.pumpAndSettle();
    expect(description(3), findsOneWidget);

    await tapVisible(tester, find.text('제3자 제공'));
    await tester.pumpAndSettle();
    expect(description(3), findsNothing);
  });

  for (final (size, scale) in [
    (const Size(320, 640), 1.0),
    (const Size(360, 740), 1.5),
    (const Size(1200, 800), 1.0),
  ]) {
    testWidgets('${size.width.toInt()} 폭, 글자 $scale배에서도 깨지지 않아요', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpHome(
        tester,
        size: size,
        picked: [_file('a.png'), _file('b.png')],
      );
      await tapVisible(tester, find.text('업로드 파일 선택'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final tab in InspectTab.values) {
        await tapVisible(
          tester,
          find.byKey(ValueKey('inspect-tab-${tab.name}')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: tab.label);
      }
      for (var i = 1; i <= 10; i++) {
        final item = find.byKey(ValueKey('field-guide-$i'));
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        if (i > 1) {
          await tester.tap(find.text(homeFieldGuides[i - 1].title));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull, reason: '항목 $i');
      }
    });
  }

  group('홈 문구는 prompts/fields.md와 같아요', () {
    final source = File(
      '../prompts/fields.md',
    ).readAsStringSync().replaceAll('\r\n', '\n');
    List<String> after(String prefix) => [
      for (final line in source.split('\n'))
        if (line.startsWith(prefix)) line.substring(prefix.length).trim(),
    ];

    test('10가지 항목의 설명', () {
      expect(
        homeFieldGuides.map((g) => g.description),
        after('- **홈 화면 문구**:'),
      );
    });

    test('10가지 항목의 대표 예시와 등급', () {
      expect(
        homeFieldGuides.map((g) => '(${g.exampleLevel.label})**: ${g.example}'),
        after('- **대표 예시 '),
      );
    });

    test('신호등 설명', () {
      for (final MapEntry(key: level, value: lines)
          in homeSignalGuides.entries) {
        expect(source, contains('| ${level.label} | ${lines.join(' ')} |'));
      }
    });
  });
}
