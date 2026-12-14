import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/api/dify_stream.dart';
import 'package:dongjeon/floating/capture_check_screen.dart';
import 'package:dongjeon/floating/floating_button.dart';
import 'package:dongjeon/screens/analysis/analysis_screen.dart';
import 'package:dongjeon/screens/analysis/result_screen.dart';
import 'package:dongjeon/screens/home/floating_card.dart';
import 'package:dongjeon/screens/home/inspect_request.dart';
import 'package:dongjeon/screens/main_shell.dart';
import 'package:dongjeon/widgets/app_toggle.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 네이티브 플로팅 서비스 흉내 (MainActivity의 dongjeon/floating 채널)
class FakeNative {
  FakeNative({this.permission = true});

  static const channel = MethodChannel('dongjeon/floating');

  bool permission;
  bool running = false;
  Map<String, Object?>? launchAction;

  /// readCapture가 돌려줄 캡처 (1×1 PNG)
  Uint8List? capture = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==',
  );
  var movedToBack = 0;
  final calls = <String>[];

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'hasPermission':
              return permission;
            case 'start':
              if (!permission) return false;
              running = true;
              return true;
            case 'stop':
              running = false;
              return null;
            case 'isRunning':
              return running;
            case 'takeLaunchAction':
              final a = launchAction;
              launchAction = null;
              return a;
            case 'readCapture':
              return capture;
            case 'moveToBack':
              movedToBack++;
              return true;
          }
          return null;
        });
  }

  /// 네이티브 → Dart 호출 (서비스가 꺼졌을 때, 메뉴로 앱을 열었을 때)
  Future<void> send(String method, Object? arguments) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, arguments),
          ),
          (_) {},
        );
  }
}

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  captureFlowTests();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(FakeNative.channel, null);
  });

  testWidgets('네이티브가 없으면(웹·테스트) 카드를 숨겨요', (tester) async {
    await tester.pumpWidget(
      _wrap(FloatingCard(floating: FloatingButton(supported: true))),
    );
    await tester.pumpAndSettle();
    expect(find.text('떠 있는 동전 버튼'), findsNothing);
  });

  testWidgets('Android가 아니면 카드를 숨겨요', (tester) async {
    FakeNative().install();
    await tester.pumpWidget(
      _wrap(FloatingCard(floating: FloatingButton(supported: false))),
    );
    await tester.pumpAndSettle();
    expect(find.text('떠 있는 동전 버튼'), findsNothing);
  });

  testWidgets('권한이 있으면 토글로 켜고 꺼요', (tester) async {
    final native = FakeNative()..install();
    final floating = FloatingButton(supported: true);
    await tester.pumpWidget(_wrap(FloatingCard(floating: floating)));
    await tester.pumpAndSettle();
    expect(find.text('떠 있는 동전 버튼'), findsOneWidget);

    await tester.tap(find.byType(AppToggle));
    await tester.pumpAndSettle();
    expect(native.calls, contains('start'));
    expect(floating.isRunning, isTrue);
    expect(tester.widget<AppToggle>(find.byType(AppToggle)).value, isTrue);

    await tester.tap(find.byType(AppToggle));
    await tester.pumpAndSettle();
    expect(native.calls, contains('stop'));
    expect(floating.isRunning, isFalse);
  });

  testWidgets('권한이 없으면 안내 시트를 보여 주고, 설정을 열어요', (tester) async {
    final native = FakeNative(permission: false)..install();
    final floating = FloatingButton(supported: true);
    await tester.pumpWidget(_wrap(FloatingCard(floating: floating)));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(AppToggle));
    await tester.pumpAndSettle();
    expect(find.text('다른 앱 위에 표시 권한이 필요해요'), findsOneWidget);
    expect(native.calls, isNot(contains('start')));

    await tester.tap(find.text('설정 열기'));
    await tester.pumpAndSettle();
    expect(native.calls, contains('openPermissionSettings'));

    // 설정에서 권한을 켜고 돌아오면 바로 켜져요.
    native.permission = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(floating.isRunning, isTrue);
  });

  testWidgets('알림이나 드래그로 꺼지면 토글도 꺼져요', (tester) async {
    final native = FakeNative()..install();
    native.running = true;
    final floating = FloatingButton(supported: true);
    await floating.init();
    await tester.pumpWidget(_wrap(FloatingCard(floating: floating)));
    await tester.pumpAndSettle();
    expect(tester.widget<AppToggle>(find.byType(AppToggle)).value, isTrue);

    await native.send('onRunningChanged', false);
    await tester.pumpAndSettle();
    expect(tester.widget<AppToggle>(find.byType(AppToggle)).value, isFalse);
  });

  test('메뉴로 앱을 열었을 때의 동작을 전달해요 (처음 열 때 + 열려 있을 때)', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final native = FakeNative()
      ..launchAction = {'action': FloatingButton.actionGuide, 'path': null}
      ..install();
    final floating = FloatingButton(supported: true);
    final got = <FloatingAction>[];
    floating.actions.listen(got.add);
    await floating.init();
    await native.send('onAction', {
      'action': FloatingButton.actionCapture,
      'path': '/cache/floating_capture/capture_1.png',
    });
    await native.send('onAction', 'guide'); // 모르는 형식은 무시
    await Future<void>.delayed(Duration.zero);
    expect(got, [
      const FloatingAction(FloatingButton.actionGuide),
      const FloatingAction(
        FloatingButton.actionCapture,
        path: '/cache/floating_capture/capture_1.png',
      ),
    ]);
  });

  testWidgets('사용 안내 시트', (tester) async {
    await tester.pumpWidget(_wrap(const FloatingGuideSheet()));
    expect(find.text('동전 버튼 사용법'), findsOneWidget);
    expect(find.textContaining('아래 X에 놓으면 꺼져요'), findsOneWidget);
  });
}

/// 테스트에서 이벤트를 직접 보내는 분석 서비스
class _ManualService implements AnalysisService {
  final runs = <(AnalysisInput, StreamController<AnalysisEvent>)>[];

  @override
  Stream<AnalysisEvent> analyze(AnalysisInput input) {
    final c = StreamController<AnalysisEvent>(sync: true);
    runs.add((input, c));
    return c.stream;
  }
}

void captureFlowTests() {
  group('플로팅 캡처 → 분석 (T30)', () {
    late FakeNative native;
    late _ManualService service;

    Future<void> pumpShell(WidgetTester tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      native = FakeNative()..install();
      service = _ManualService();
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [appRouteObserver],
          home: MainShell(
            floating: FloatingButton(supported: true),
            createService: () => service,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await native.send('onAction', {
        'action': FloatingButton.actionCapture,
        'path': '/cache/floating_capture/capture_1.png',
      });
      await tester.pumpAndSettle();
    }

    testWidgets('확인 → 검사하기 → 결과, 결과를 닫으면 가입하던 앱으로', (tester) async {
      await pumpShell(tester);
      expect(native.calls, contains('readCapture'));
      expect(find.byType(CaptureCheckScreen), findsOneWidget);

      await tester.tap(find.text(CaptureCheckScreen.analyzeLabel));
      // 로딩 스피너가 계속 돌아서 pumpAndSettle 대신 시간을 넘겨요.
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.byType(AnalysisScreen), findsOneWidget);
      expect(service.runs, hasLength(1));
      final input = service.runs.single.$1 as ImagesInput;
      expect(input.images.single.resolvedMimeType, 'image/png');
      expect(input.images.single.bytes, native.capture);
      expect(native.movedToBack, 0);

      final ok = DifyEventInterpreter.parseResult(
        File('assets/mock/result_ok.json').readAsStringSync(),
      );
      service.runs.single.$2.add(ok);
      await tester.pump(AnalysisScreen.doneHold);
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(native.movedToBack, 0, reason: '결과를 보는 동안은 앱에 있어요');

      await tester.tap(find.byTooltip('뒤로가기'));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsNothing);
      expect(native.movedToBack, 1);
    });

    testWidgets('글자를 못 읽어 링크로 넣기를 누르면 앱에 머물며 링크 탭을 열어요', (tester) async {
      addTearDown(() => inspectRequests.value = null);
      await pumpShell(tester);
      await tester.tap(find.text(CaptureCheckScreen.analyzeLabel));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      service.runs.single.$2.add(
        AnalysisFailed(
          AnalysisError(
            kind: AnalysisFailureKind.result,
            code: AnalysisErrorCode.unreadable,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('링크로 넣기'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalysisScreen), findsNothing);
      expect(find.byKey(const ValueKey('inspect-link')), findsOneWidget);
      expect(native.movedToBack, 0);
    });

    testWidgets('다시 캡처를 누르면 분석하지 않고 가입하던 앱으로', (tester) async {
      await pumpShell(tester);
      await tester.tap(find.text(CaptureCheckScreen.retakeLabel));
      await tester.pumpAndSettle();
      expect(service.runs, isEmpty);
      expect(native.movedToBack, 1);
    });

    testWidgets('한 장 더 찍으면 앞의 캡처와 함께 확인하고 같이 검사해요 (T46)', (tester) async {
      await pumpShell(tester);
      await tester.tap(find.text(CaptureCheckScreen.addLabel));
      await tester.pumpAndSettle();
      expect(native.movedToBack, 1);
      expect(find.byType(CaptureCheckScreen), findsNothing);

      await native.send('onAction', {
        'action': FloatingButton.actionCapture,
        'path': '/cache/floating_capture/capture_2.png',
      });
      await tester.pumpAndSettle();
      expect(find.text('2/2'), findsOneWidget);
      await tester.tap(find.text('2장 ${CaptureCheckScreen.analyzeLabel}'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      final input = service.runs.single.$1 as ImagesInput;
      expect(input.images.map((f) => f.filename), [
        'capture_01.png',
        'capture_02.png',
      ]);
    });

    testWidgets('확인 화면을 닫으면 모아 둔 캡처도 버리고 앱에 머물러요', (tester) async {
      await pumpShell(tester);
      await tester.tap(find.text(CaptureCheckScreen.addLabel));
      await tester.pumpAndSettle();
      await native.send('onAction', {
        'action': FloatingButton.actionCapture,
        'path': '/cache/floating_capture/capture_2.png',
      });
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      await native.send('onAction', {
        'action': FloatingButton.actionCapture,
        'path': '/cache/floating_capture/capture_3.png',
      });
      await tester.pumpAndSettle();
      expect(find.text('1/1'), findsOneWidget);
    });

    testWidgets('확인 화면에서 뒤로 가면 앱에 머물러요', (tester) async {
      await pumpShell(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CaptureCheckScreen), findsNothing);
      expect(service.runs, isEmpty);
      expect(native.movedToBack, 0);
    });

    testWidgets('캡처를 못 읽으면 안내해요', (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      native = FakeNative()
        ..capture = null
        ..install();
      await tester.pumpWidget(
        MaterialApp(home: MainShell(floating: FloatingButton(supported: true))),
      );
      await tester.pumpAndSettle();
      await native.send('onAction', {
        'action': FloatingButton.actionCapture,
        'path': '/x.png',
      });
      await tester.pumpAndSettle();
      expect(find.byType(CaptureCheckScreen), findsNothing);
      expect(find.textContaining('캡처를 불러오지 못했어요'), findsOneWidget);
    });
  });
}
