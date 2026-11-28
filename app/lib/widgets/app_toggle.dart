import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';

/// 토글 55×30 (Figma `47:1405`)
class AppToggle extends StatelessWidget {
  const AppToggle({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  static const _duration = Duration(milliseconds: 150);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: _duration,
          width: 55,
          height: 30,
          padding: const EdgeInsets.all(3.5),
          decoration: BoxDecoration(
            color: value ? AppColors.main : AppColors.toggleOff,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: AnimatedAlign(
            duration: _duration,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: const SizedBox.square(
              dimension: 23,
              child: DecoratedBox(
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
