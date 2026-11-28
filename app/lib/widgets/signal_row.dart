import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';
import '../theme/risk_level.dart';
import 'app_icons.dart';
import 'level_dot.dart';

/// 항목별 신호등 행 (Figma `53:4257`)
class SignalRow extends StatelessWidget {
  const SignalRow({
    super.key,
    required this.level,
    required this.fieldLabel,
    required this.title,
    this.onTap,
  });

  final RiskLevel level;

  /// 항목 이름. 예: "제3자 제공"
  final String fieldLabel;

  /// 카드 제목
  final String title;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isUnknown = level == RiskLevel.unknown;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.l,
          vertical: 28,
        ),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppColors.dividerStrong, width: 1.6),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      LevelDot(level),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        level.label,
                        style: AppText.of(
                          14,
                          weight: AppText.semiBold,
                          color: level.color,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.m),
                      Flexible(
                        child: Text(
                          fieldLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.of(
                            14,
                            weight: AppText.medium,
                            color: isUnknown
                                ? AppColors.gray
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    title,
                    style: AppText.of(
                      17,
                      weight: AppText.semiBold,
                      color: isUnknown
                          ? AppColors.textMuted
                          : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.l),
            const ArrowRightIcon(),
          ],
        ),
      ),
    );
  }
}
