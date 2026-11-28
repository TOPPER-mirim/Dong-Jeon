import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';

/// 스플래시 (Figma `49:3285`)
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  /// 디자인 프레임 크기
  static const double _frameWidth = 402;
  static const double _frameHeight = 874;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.main,
      body: LayoutBuilder(
        builder: (context, constraints) {
          // 폭에 맞춰 늘리되, 태블릿처럼 넓은 화면에서는 더 키우지 않아요.
          final scale = (constraints.maxWidth / _frameWidth).clamp(0.0, 1.5);
          final left = (constraints.maxWidth - _frameWidth * scale) / 2;
          final top = (constraints.maxHeight - _frameHeight * scale) / 2;
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                left: left - 418.15 * scale,
                top: top + 328.01 * scale,
                width: 1227.72 * scale,
                height: 1227.72 * scale,
                child: SvgPicture.asset(
                  'assets/splash/background_glow.svg',
                  fit: BoxFit.fill,
                ),
              ),
              Center(
                child: Image.asset(
                  'assets/splash/face.png',
                  width: 402 * scale,
                  semanticLabel: '동전',
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
