import 'package:flutter/material.dart';

import 'screens/main_shell.dart';
import 'screens/splash_screen.dart';
import 'theme/app_theme.dart';

/// 이름이 있는 화면 경로. 새 화면은 여기에 추가해요.
abstract final class AppRoutes {
  static const splash = '/';
  static const main = '/main';
}

class DongjeonApp extends StatelessWidget {
  const DongjeonApp({
    super.key,
    this.splashDuration = const Duration(milliseconds: 1200),
  });

  final Duration splashDuration;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '동전',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      initialRoute: AppRoutes.splash,
      navigatorObservers: [appRouteObserver],
      // 기본 동작은 '/main' 앞에 '/'도 함께 쌓으므로 첫 화면을 하나만 만들어요.
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: AppRoutes.splash),
          builder: (_) => _SplashGate(duration: splashDuration),
        ),
      ],
      routes: {AppRoutes.main: (_) => const MainShell()},
    );
  }
}

/// 스플래시를 잠깐 보여주고 메인 화면으로 바꿔요.
class _SplashGate extends StatefulWidget {
  const _SplashGate({required this.duration});

  final Duration duration;

  @override
  State<_SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<_SplashGate> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(widget.duration, () {
      if (mounted) {
        Navigator.of(context).pushReplacementNamed(AppRoutes.main);
      }
    });
  }

  @override
  Widget build(BuildContext context) => const SplashScreen();
}
