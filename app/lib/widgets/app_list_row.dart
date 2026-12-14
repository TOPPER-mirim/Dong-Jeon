import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';
import '../theme/risk_level.dart';
import 'app_icons.dart';
import 'level_dot.dart';

/// 앱 목록 행. 둘러보기(Figma `30:763`)와 기록(`43:704`)에서 함께 써요.
class AppListRow extends StatelessWidget {
  const AppListRow({
    super.key,
    required this.appName,
    required this.level,
    required this.caption,
    this.icon,
    this.showArrow = false,
    this.unnamed = false,
    this.trailing,
    this.onTap,
  });

  final String appName;
  final RiskLevel level;

  /// 둘째 줄. 예: "쇼핑 · 2026.11.18 기준", "쇼핑 · 오후 8:34"
  final String caption;

  /// 48×48 앱 아이콘. 없으면 회색 상자를 보여줘요.
  final Widget? icon;

  /// 기록 목록처럼 오른쪽에 `>`를 보여줄지
  final bool showArrow;

  /// 이름을 모르는 앱이면 이름을 회색으로 보여줘요 (Figma `269:7483`).
  final bool unnamed;

  /// 오른쪽 끝에 놓는 것 (기록의 "이름 넣기")
  final Widget? trailing;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.xxl,
        ),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Transform.translate(
                    offset: const Offset(0, -2),
                    child: LevelDot(level, size: 10),
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.m),
                    child: SizedBox.square(
                      dimension: 48,
                      child:
                          icon ??
                          const ColoredBox(color: AppColors.iconPlaceholder),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.ml),
                  Expanded(child: _texts()),
                ],
              ),
            ),
            if (trailing case final widget?) ...[
              const SizedBox(width: AppSpacing.m),
              widget,
            ],
            if (showArrow) ...[
              const SizedBox(width: AppSpacing.xl),
              const ArrowRightIcon(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _texts() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.of(
                  16,
                  weight: AppText.semiBold,
                  color: unnamed ? AppColors.textMuted : AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              level.label,
              style: AppText.of(
                14,
                weight: AppText.semiBold,
                color: level.textColor,
              ),
            ),
          ],
        ),
        Text(
          caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.of(15, color: AppColors.textBody),
        ),
      ],
    );
  }
}
