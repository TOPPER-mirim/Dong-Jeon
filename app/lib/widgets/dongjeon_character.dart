import 'package:flutter/widgets.dart';

import '../theme/app_colors.dart';
import '../theme/risk_level.dart';

/// 신호등 캐릭터.
///
/// [size]는 동그라미 지름이에요. 바깥으로 퍼지는 빛은 레이아웃 크기를 차지하지 않아요.
class DongjeonCharacter extends StatelessWidget {
  const DongjeonCharacter(this.level, {super.key, required this.size});

  final RiskLevel level;
  final double size;

  /// 에셋 한 변(468) / 동그라미 지름(268)
  static const double _glowRatio = 468 / 268;

  @override
  Widget build(BuildContext context) {
    final asset = level.characterAsset;
    return Semantics(
      label: '${level.label} 신호등',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: asset == null
            // "확인 불가" 캐릭터는 디자인에 없어서 회색 원으로만 표시해요.
            ? const DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.gray,
                  shape: BoxShape.circle,
                ),
              )
            : OverflowBox(
                maxWidth: size * _glowRatio,
                maxHeight: size * _glowRatio,
                child: Image.asset(
                  asset,
                  width: size * _glowRatio,
                  height: size * _glowRatio,
                ),
              ),
      ),
    );
  }
}
