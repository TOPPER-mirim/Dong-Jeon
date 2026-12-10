import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'screens/main_shell.dart';
import 'screens/splash_screen.dart';
import 'theme/app_colors.dart';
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
    this.mobileFrame = kIsWeb,
  });

  final Duration splashDuration;

  /// 넓은 화면(PC 웹)에서 모바일 폭으로 가운데 보여줄지 (T31)
  final bool mobileFrame;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '동전',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      initialRoute: AppRoutes.splash,
      navigatorObservers: [appRouteObserver],
      builder: mobileFrame
          ? (context, child) => MobileFrame(child: child ?? const SizedBox())
          : null,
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

/// PC 웹처럼 넓은 화면에서 앱을 모바일 폭으로 가운데에 보여줘요 (T31).
/// 화면이 좁으면(휴대폰 브라우저) 그대로 꽉 채워요.
class MobileFrame extends StatelessWidget {
  const MobileFrame({super.key, required this.child});

  /// 디자인 기준 폭(402)에 여유를 둔 최대 폭
  static const maxWidth = 440.0;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.size.width <= maxWidth) return child;
    return ColoredBox(
      color: AppColors.tabTrack,
      child: Center(
        child: SizedBox(
          width: maxWidth,
          // 화면 크기를 읽는 위젯이 바깥 창이 아니라 이 폭에 맞추도록 바꿔요.
          child: MediaQuery(
            data: media.copyWith(size: Size(maxWidth, media.size.height)),
            child: ClipRect(child: child),
          ),
        ),
      ),
    );
  }
}
