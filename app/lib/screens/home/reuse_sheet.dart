import 'package:flutter/material.dart';

import '../../data/catalog.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_sheet_button.dart';
import '../../widgets/category_icon.dart';
import '../../widgets/level_dot.dart';

/// 이미 분석한 앱일 때 고르는 것 (T37)
enum ReuseChoice { saved, fresh }

/// "이미 분석한 앱이에요" 시트. 닫으면 null (아무것도 하지 않아요).
/// 최종 디자인 `278:14380` (T49).
Future<ReuseChoice?> showReuseSheet(BuildContext context, CatalogApp app) =>
    showAppBottomSheet<ReuseChoice>(
      context,
      builder: (_) => ReuseSheet(app: app),
    );

class ReuseSheet extends StatelessWidget {
  const ReuseSheet({super.key, required this.app});

  final CatalogApp app;

  static const title = '이미 분석한 앱이에요';
  static const savedLabel = '지난 결과 보기';
  static const freshLabel = '새로 분석하기';

  static String body(CatalogApp app) {
    final d = app.analyzedAt;
    return '${d.year}년 ${d.month}월 ${d.day}일에 분석했어요.\n'
        '약관은 그 뒤에 바뀌었을 수 있어요.';
  }

  static const note = '새로 분석하면 기록에 새 결과가 더해지고,\n지난 결과도 그대로 남아요.';

  @override
  Widget build(BuildContext context) {
    final level = app.overall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox.square(
                dimension: 54,
                child: CategoryAppIcon(app.category),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppText.of(20, weight: AppText.bold, height: 1.2),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.l,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${app.appName} · ${app.category.label}',
                        style: AppText.of(
                          14,
                          color: AppColors.textBody,
                          height: 1.2,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LevelDot(level),
                          const SizedBox(width: AppSpacing.s),
                          Text(
                            level.label,
                            style: AppText.of(
                              14,
                              weight: AppText.semiBold,
                              color: level.textColor,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.l),
        Text(body(app), style: AppText.of(16)),
        const SizedBox(height: 18),
        Text(note, style: AppText.of(14, color: AppColors.textMuted)),
        const SizedBox(height: AppSpacing.xxl),
        Row(
          children: [
            Expanded(
              child: AppSheetButton(
                key: const ValueKey('reuse-saved'),
                label: savedLabel,
                primary: false,
                onPressed: () => Navigator.of(context).pop(ReuseChoice.saved),
              ),
            ),
            const SizedBox(width: AppSpacing.l),
            Expanded(
              child: AppSheetButton(
                key: const ValueKey('reuse-fresh'),
                label: freshLabel,
                primary: true,
                onPressed: () => Navigator.of(context).pop(ReuseChoice.fresh),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
