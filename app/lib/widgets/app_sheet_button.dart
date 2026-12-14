import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';

/// 바텀시트 아래 나란히 놓는 두 버튼 (Figma `278:14380`, `272:10061`).
/// [primary]면 파란 버튼, 아니면 회색 버튼이에요.
class AppSheetButton extends StatelessWidget {
  const AppSheetButton({
    super.key,
    required this.label,
    required this.primary,
    required this.onPressed,
  });

  final String label;
  final bool primary;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: primary ? AppColors.main : AppColors.restBackground,
        foregroundColor: primary ? AppColors.surface : AppColors.tabTextOn,
        minimumSize: const Size.fromHeight(54),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: AppText.fontFamily,
            fontSize: 17,
            fontWeight: AppText.bold,
          ),
        ),
      ),
    );
  }
}
