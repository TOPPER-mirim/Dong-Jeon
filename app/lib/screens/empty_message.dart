import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';

/// 빈 목록·에러 안내. 디자인에 없어서 기록·둘러보기가 같은 모양을 써요
/// (`docs/design-map.md` "디자인 팀에 확인할 것").
class EmptyMessage extends StatelessWidget {
  const EmptyMessage({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.screen),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppText.of(
                16,
                weight: AppText.semiBold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.s),
            Text(
              body,
              textAlign: TextAlign.center,
              style: AppText.of(14, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
