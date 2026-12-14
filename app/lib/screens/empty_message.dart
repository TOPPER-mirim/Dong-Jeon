import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';
import '../theme/risk_level.dart';
import '../widgets/dongjeon_character.dart';

/// 빈 목록·에러 안내 (최종 디자인 `272:11397` 기록 없음, `272:10734` 검색 결과 없음,
/// `272:12166` 조건에 맞는 기록 없음, T49).
///
/// 신호등 캐릭터 + 제목(22) + 설명(16) + 버튼(폭 300). [character]가 null이면 캐릭터를 빼요.
class EmptyMessage extends StatelessWidget {
  const EmptyMessage({
    super.key,
    required this.title,
    required this.body,
    this.character = RiskLevel.unknown,
    this.actionLabel,
    this.onAction,
    this.outlinedAction = false,
  });

  final String title;
  final String body;
  final RiskLevel? character;

  /// 버튼 글자. null이면 버튼이 없어요.
  final String? actionLabel;
  final VoidCallback? onAction;

  /// 테두리만 있는 버튼 (필터 초기화). 아니면 파란 버튼.
  final bool outlinedAction;

  @override
  Widget build(BuildContext context) {
    final label = actionLabel;
    final level = character;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.screen),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (level != null) ...[
              DongjeonCharacter(level, size: 115),
              const SizedBox(height: AppSpacing.xl),
            ],
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppText.of(
                22,
                weight: AppText.bold,
                color: AppColors.textPrimary,
                height: 1.5,
              ),
            ),
            Text(
              body,
              textAlign: TextAlign.center,
              style: AppText.of(16, color: AppColors.textMuted, height: 1.5),
            ),
            if (label != null) ...[
              const SizedBox(height: AppSpacing.xxl),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: SizedBox(
                  width: double.infinity,
                  child: _ActionButton(
                    label: label,
                    outlined: outlinedAction,
                    onPressed: onAction,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.outlined,
    required this.onPressed,
  });

  final String label;
  final bool outlined;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.m),
    );
    const padding = EdgeInsets.symmetric(horizontal: 10, vertical: 14);
    final text = Text(
      label,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontFamily: AppText.fontFamily,
        fontSize: 17,
        fontWeight: AppText.bold,
        height: 1.5,
        letterSpacing: -0.34,
      ),
    );
    if (outlined) {
      return OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.main,
          side: const BorderSide(color: AppColors.main),
          padding: padding,
          shape: shape,
        ),
        child: text,
      );
    }
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.main,
        foregroundColor: AppColors.surface,
        padding: padding,
        shape: shape,
      ),
      child: text,
    );
  }
}
