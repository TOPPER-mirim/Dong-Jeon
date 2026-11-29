import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import 'analysis_assets.dart';

/// 로딩 단계 한 줄 (Figma Loading_Module `21:316`). [done]이면 체크가 켜져요.
class LoadingStep extends StatelessWidget {
  const LoadingStep({
    super.key,
    required this.message,
    required this.done,
    this.current = false,
  });

  /// 체크가 켜질 때 상자 색·아이콘·글자 색이 서서히 바뀌는 시간
  static const fadeDuration = Duration(milliseconds: 500);
  static const _fadeCurve = Curves.easeInOut;

  final String message;
  final bool done;

  /// 지금 진행 중인 단계. 디자인에는 켜짐·꺼짐만 있어서 모양은 꺼짐과 같고,
  /// 화면 읽기 도구에만 알려요.
  final bool current;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: current,
      value: done
          ? '완료'
          : current
          ? '진행 중'
          : '기다리는 중',
      child: CustomPaint(
        foregroundPainter: const _InnerShadowPainter(),
        child: AnimatedContainer(
          duration: fadeDuration,
          curve: _fadeCurve,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 20),
          decoration: BoxDecoration(
            color: done ? AppColors.surface : AppColors.loadingStepOff,
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: Row(
            children: [
              // 빈 동그라미 위로 체크가 서서히 나타나요.
              AnimatedSwitcher(
                duration: fadeDuration,
                switchInCurve: _fadeCurve,
                switchOutCurve: _fadeCurve,
                child: SvgPicture.asset(
                  done ? AnalysisAssets.stepDone : AnalysisAssets.stepPending,
                  key: ValueKey(done),
                ),
              ),
              const SizedBox(width: AppSpacing.l),
              Expanded(
                child: AnimatedDefaultTextStyle(
                  duration: fadeDuration,
                  curve: _fadeCurve,
                  style: AppText.of(
                    18,
                    weight: AppText.medium,
                    color: done
                        ? AppColors.inputTitle
                        : AppColors.accordionTitle,
                  ),
                  child: Text(message),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 아래쪽 안으로 번지는 파란 그림자 (inset 0 -4 4).
/// Flutter의 [BoxShadow]는 안쪽 그림자를 그리지 못해요.
class _InnerShadowPainter extends CustomPainter {
  const _InnerShadowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(AppRadius.xl),
    );
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(16))
      ..addRRect(shape.shift(const Offset(0, -4)));
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawPath(
        outside,
        Paint()
          ..color = AppColors.loadingStepShadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_InnerShadowPainter oldDelegate) => false;
}
