import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/floating/capture_check_screen.dart';
import 'package:dongjeon/floating/floating_button.dart';
import 'package:dongjeon/floating/frame_select.dart';
import 'package:dongjeon/floating/record_frames.dart';
import 'package:dongjeon/floating/record_preview_screen.dart';
import 'package:dongjeon/screens/analysis/analysis_screen.dart';
import 'package:dongjeon/screens/main_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('dongjeon/floating');

/// 1×1 PNG
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==',
);

/// 녹화 쪽 네이티브 흉내
class _FakeNative {
  final calls = <MethodCall>[];

  /// readRecordCandidates가 돌려줄 값
  Map<String, Object?>? candidates;

  /// extractRecordFrames가 돌려줄 PNG 수 (null = 실패)
  bool extractFails = false;

  var movedToBack = 0;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'isRunning':
              return true;
            case 'readRecordCandidates':
              return candidates;
            case 'extractRecordFrames':
              if (extractFails) return null;
              final times = (call.arguments as Map)['times'] as List;
              return [for (final _ in times) _png];
            case 'moveToBack':
              movedToBack++;
              return true;
          }
          return null;
        });
  }

  Iterable<String> get methods => calls.map((c) => c.method);

  Future<void> send(String method, Object? arguments) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            _channel.name,
            const StandardMethodCodec().encodeMethodCall(
              MethodCall(method, arguments),
            ),
            (_) {},
          );
}

/// 같은 화면 [n]장 (가로 8, 세로 16): 고르면 첫 장만 남아요
Map<String, Object?> _stillCandidates(int n, {int w = 8, int h = 16}) => {
  'times': Int64List.fromList([for (var i = 0; i < n; i++) i * 250000]),
  'width': w,
  'height': h,
  'pixels': Uint8List(n * w * h)..fillRange(0, n * w * h, 255),
};

Future<FrameSelection> _selectHere(RecordCandidates c) async =>
    selectFrames(c.smalls());

FrameSelection _selection({int kept = 3, int before = 3, int gaps = 0}) =>
    FrameSelection(
      kept: [for (var i = 0; i < kept; i++) i],
      selectedBeforeLimit: before,
      gaps: gaps,
      changes: 0,
      still: kept,
    );

class _ManualService implements AnalysisService {
  final runs = <AnalysisInput>[];

  @override
  Stream<AnalysisEvent> analyze(AnalysisInput input) {
    runs.add(input);
    return StreamController<AnalysisEvent>().stream;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('녹화에서 장면 꺼내기 (loadRecordingFrames)', () {
    late _FakeNative native;
    late FloatingButton floating;

    setUp(() {
      native = _FakeNative()..install();
      floating = FloatingButton(supported: true);
    });

    test('후보 → 고르기 → 고른 시각만 PNG로 꺼내요', () async {
      native.candidates = _stillCandidates(6);
      final r = await loadRecordingFrames(
        '/cache/floating_capture/record_1.mp4',
        floating: floating,
        select: _selectHere,
      );
      expect(r, isNotNull);
      expect(r!.images, hasLength(1));
      expect(r.candidateCount, 6);
      final extract = native.calls.singleWhere(
        (c) => c.method == 'extractRecordFrames',
      );
      expect((extract.arguments as Map)['times'], [0]);
      final read = native.calls.firstWhere(
        (c) => c.method == 'readRecordCandidates',
      );
      expect((read.arguments as Map)['everyMs'], FrameSelect.sampleMs);
      expect((read.arguments as Map)['width'], FrameSelect.smallWidth);
    });

    test('후보를 못 읽으면 영상을 지우고 null', () async {
      native.candidates = null;
      final r = await loadRecordingFrames(
        '/x.mp4',
        floating: floating,
        select: _selectHere,
      );
      expect(r, isNull);
      expect(native.methods, contains('deleteCapture'));
    });

    test('크기가 맞지 않는 후보는 받지 않아요', () async {
      native.candidates = _stillCandidates(3)..['height'] = 99;
      final r = await loadRecordingFrames(
        '/x.mp4',
        floating: floating,
        select: _selectHere,
      );
      expect(r, isNull);
      expect(native.methods, isNot(contains('extractRecordFrames')));
    });

    test('장면을 못 꺼내면 영상을 지우고 null', () async {
      native
        ..candidates = _stillCandidates(3)
        ..extractFails = true;
      final r = await loadRecordingFrames(
        '/x.mp4',
        floating: floating,
        select: _selectHere,
      );
      expect(r, isNull);
      expect(native.methods, contains('deleteCapture'));
    });
  });

  group('플로팅 녹화 → 확인 → 분석 (T30)', () {
    late _FakeNative native;
    late _ManualService service;
    late Completer<RecordedFrames?> loading;

    Future<void> pumpShell(WidgetTester tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      native = _FakeNative()..install();
      service = _ManualService();
      loading = Completer();
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [appRouteObserver],
          home: MainShell(
            floating: FloatingButton(supported: true),
            createService: () => service,
            loadRecording: (_) => loading.future,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await native.send('onAction', {
        'action': FloatingButton.actionRecord,
        'path': '/cache/floating_capture/record_1.mp4',
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    RecordedFrames frames(FrameSelection sel) => RecordedFrames(
      images: [for (final _ in sel.kept) _png],
      selection: sel,
      candidateCount: 40,
    );

    testWidgets('고르는 동안 기다림 → 장면 확인 → 검사하기면 장면 여러 장을 images로 보내요', (
      tester,
    ) async {
      await pumpShell(tester);
      expect(find.text(RecordPreviewScreen.loadingText), findsOneWidget);

      loading.complete(frames(_selection()));
      await tester.pumpAndSettle();
      expect(find.text(CaptureCheckScreen.title), findsOneWidget);
      expect(find.text(RecordPreviewScreen.countLabel(3, 3)), findsOneWidget);
      expect(find.text(RecordPreviewScreen.truncatedNotice), findsNothing);

      await tester.tap(find.text(RecordPreviewScreen.analyzeLabel(3)));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.byType(AnalysisScreen), findsOneWidget);
      final input = service.runs.single as ImagesInput;
      expect(input.images.map((f) => f.filename), [
        'record_01.png',
        'record_02.png',
        'record_03.png',
      ]);
      expect(input.images.first.resolvedMimeType, 'image/png');
    });

    testWidgets('10장을 넘으면 앞부분만 검사한다고, 빨리 넘긴 곳이 있으면 빠졌을 수 있다고 알려요', (
      tester,
    ) async {
      await pumpShell(tester);
      loading.complete(frames(_selection(kept: 10, before: 14, gaps: 1)));
      await tester.pumpAndSettle();
      expect(find.text(RecordPreviewScreen.truncatedNotice), findsOneWidget);
      expect(find.text(RecordPreviewScreen.gapNotice), findsOneWidget);
    });

    testWidgets('장면을 눌러 빼면 그 장면은 보내지 않고, 다시 누르면 넣어요 (T47)', (tester) async {
      await pumpShell(tester);
      loading.complete(frames(_selection()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('scene-1')));
      await tester.pump();
      expect(find.text(RecordPreviewScreen.countLabel(2, 3)), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('scene-0')));
      await tester.tap(find.byKey(const ValueKey('scene-2')));
      await tester.pump();
      final start = find.widgetWithText(
        CheckBottomButton,
        RecordPreviewScreen.analyzeLabel(0),
      );
      expect(tester.widget<CheckBottomButton>(start).onPressed, isNull);

      await tester.tap(find.byKey(const ValueKey('scene-2')));
      await tester.pump();
      await tester.tap(find.text(RecordPreviewScreen.analyzeLabel(1)));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      final input = service.runs.single as ImagesInput;
      expect(input.images, hasLength(1));
      expect(input.images.single.filename, 'record.png');
    });

    testWidgets('320 폭, 글자 1.5배에서도 깨지지 않아요', (tester) async {
      await pumpShell(tester);
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      loading.complete(frames(_selection(kept: 10, before: 14, gaps: 1)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byTooltip('닫기')).right,
        lessThanOrEqualTo(
          tester.getRect(find.text(CaptureCheckScreen.title)).left,
        ),
      );
    });

    testWidgets('닫기를 누르면 분석하지 않고 앱에 머물러요', (tester) async {
      await pumpShell(tester);
      loading.complete(frames(_selection()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(service.runs, isEmpty);
      expect(native.movedToBack, 0);
    });

    testWidgets('다시 녹화하기를 누르면 분석하지 않고 가입하던 앱으로', (tester) async {
      await pumpShell(tester);
      loading.complete(frames(_selection()));
      await tester.pumpAndSettle();
      await tester.tap(find.text(RecordPreviewScreen.retakeLabel));
      await tester.pumpAndSettle();
      expect(service.runs, isEmpty);
      expect(native.movedToBack, 1);
    });

    testWidgets('장면을 못 꺼내면 안내하고, 다시 녹화하기로 가입하던 앱으로', (tester) async {
      await pumpShell(tester);
      loading.complete(null);
      await tester.pumpAndSettle();
      expect(find.text(RecordPreviewScreen.failTitle), findsOneWidget);
      expect(find.text(RecordPreviewScreen.analyzeLabel(1)), findsNothing);
      await tester.tap(find.text(RecordPreviewScreen.retakeLabel));
      await tester.pumpAndSettle();
      expect(service.runs, isEmpty);
      expect(native.movedToBack, 1);
    });
  });
}
