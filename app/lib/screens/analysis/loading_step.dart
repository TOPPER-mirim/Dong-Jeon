import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import 'analysis_assets.dart';
import 'loading_spinner.dart';

/// 로딩 단계 한 줄 (Figma `270:3155`). 끝나면 체크가 켜지고, 진행 중이면 파란 글자와 도는 동그라미로 보여줘요.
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

  /// 지금 진행 중인 단계. [done]과 함께 켜지지 않아요.
  final bool current;

  @override
  Widget build(BuildContext context) {
    // 좁은 화면에서는 한 줄에 들어가게 줄여요. 글자를 크게 쓰는 사람에게는 줄이지 않고 줄을 바꿔요.
    final largeText = MediaQuery.textScalerOf(context).scale(18) > 18 * 1.15;
    final text = Text(message);
    final radius = current ? AppRadius.l : AppRadius.xl;
    return Semantics(
      container: true,
      liveRegion: current,
      value: done
          ? '완료'
          : current
          ? '진행 중'
          : '기다리는 중',
      child: CustomPaint(
        foregroundPainter: _InnerShadowPainter(radius),
        child: AnimatedContainer(
          duration: fadeDuration,
          curve: _fadeCurve,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 20),
          decoration: BoxDecoration(
            color: done || current
                ? AppColors.surface
                : AppColors.loadingStepOff,
            borderRadius: BorderRadius.circular(radius),
            boxShadow: [
              if (current)
                const BoxShadow(
                  color: AppColors.loadingCurrentShadow,
                  offset: Offset(0, 6),
                  blurRadius: 20,
                ),
            ],
          ),
          child: Row(
            children: [
              // 빈 동그라미 위로 체크가 서서히 나타나요.
              AnimatedSwitcher(
                duration: fadeDuration,
                switchInCurve: _fadeCurve,
                switchOutCurve: _fadeCurve,
                child: current
                    ? const LoadingSpinner(AnalysisAssets.stepCurrent)
                    : SvgPicture.asset(
                        done
                            ? AnalysisAssets.stepDone
                            : AnalysisAssets.stepPending,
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
                    weight: current ? AppText.bold : AppText.medium,
                    color: current
                        ? AppColors.main
                        : done
                        ? AppColors.inputTitle
                        : AppColors.accordionTitle,
                  ),
                  child: largeText
                      ? text
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: text,
                        ),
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
  const _InnerShadowPainter(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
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
  bool shouldRepaint(_InnerShadowPainter oldDelegate) =>
      oldDelegate.radius != radius;
}
