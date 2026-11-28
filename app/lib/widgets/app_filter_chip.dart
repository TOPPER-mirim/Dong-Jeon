import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';

/// 필터 칩 (Figma `28:566`)
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.s,
          ),
          decoration: BoxDecoration(
            color: selected ? AppColors.main : AppColors.chip,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: AppColors.chipShadow,
                      offset: Offset(0, 4),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: AppText.of(
              16,
              weight: selected ? AppText.bold : AppText.regular,
              color: selected ? AppColors.surface : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
