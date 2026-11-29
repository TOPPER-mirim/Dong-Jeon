import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';

/// 토글 55×30 (Figma `47:1405`)
class AppToggle extends StatelessWidget {
  const AppToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.scale = 1,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  /// 크기 배율. "이건 꺼도 돼요"의 전체 토글은 1.3배(71.5×39)예요.
  final double scale;

  static const _duration = Duration(milliseconds: 150);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: _duration,
          width: 55 * scale,
          height: 30 * scale,
          padding: EdgeInsets.all(3.5 * scale),
          decoration: BoxDecoration(
            color: value ? AppColors.main : AppColors.toggleOff,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: AnimatedAlign(
            duration: _duration,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: SizedBox.square(
              dimension: 23 * scale,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
