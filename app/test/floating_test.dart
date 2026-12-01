import 'package:dongjeon/floating/floating_button.dart';
import 'package:dongjeon/screens/home/floating_card.dart';
import 'package:dongjeon/widgets/app_toggle.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 네이티브 플로팅 서비스 흉내 (MainActivity의 dongjeon/floating 채널)
class FakeNative {
  FakeNative({this.permission = true});

  static const channel = MethodChannel('dongjeon/floating');

  bool permission;
  bool running = false;
  String? launchAction;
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
      ..launchAction = FloatingButton.actionGuide
      ..install();
    final floating = FloatingButton(supported: true);
    final got = <String>[];
    floating.actions.listen(got.add);
    await floating.init();
    await native.send('onAction', FloatingButton.actionOpen);
    await Future<void>.delayed(Duration.zero);
    expect(got, [FloatingButton.actionGuide, FloatingButton.actionOpen]);
  });

  testWidgets('사용 안내 시트', (tester) async {
    await tester.pumpWidget(_wrap(const FloatingGuideSheet()));
    expect(find.text('동전 버튼 사용법'), findsOneWidget);
    expect(find.textContaining('아래 X에 놓으면 꺼져요'), findsOneWidget);
  });
}
