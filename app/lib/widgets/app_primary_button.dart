import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';

/// 기본 버튼 (Figma BTN_54 `43:3133`). 부모 폭을 가득 채워요.
class AppPrimaryButton extends StatelessWidget {
  const AppPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;

  /// null이면 누를 수 없는 상태
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.main,
          foregroundColor: AppColors.surface,
          disabledBackgroundColor: AppColors.toggleOff,
          disabledForegroundColor: AppColors.surface,
          minimumSize: const Size.fromHeight(54),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.ml,
            vertical: 14,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.m),
          ),
        ),
        // 색은 버튼 상태를 따라가도록 스타일에서 지정하지 않아요.
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: AppText.fontFamily,
            fontSize: 17,
            fontWeight: AppText.bold,
            height: 1.5,
            letterSpacing: -0.34,
          ),
        ),
      ),
    );
  }
}
