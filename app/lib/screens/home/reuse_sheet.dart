import 'package:flutter/material.dart';

import '../../data/catalog.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_primary_button.dart';
import '../analysis/summary_tab.dart';

/// 이미 분석한 앱일 때 고르는 것 (T37)
enum ReuseChoice { saved, fresh }

/// "이미 분석한 앱이에요" 시트. 닫으면 null (아무것도 하지 않아요).
/// 디자인이 없어 공통 시트로 만들었어요 (docs/design-map.md 확인 목록).
Future<ReuseChoice?> showReuseSheet(BuildContext context, CatalogApp app) =>
    showAppBottomSheet<ReuseChoice>(
      context,
      builder: (_) => ReuseSheet(app: app),
    );

class ReuseSheet extends StatelessWidget {
  const ReuseSheet({super.key, required this.app});

  final CatalogApp app;

  static const title = '이미 분석한 앱이에요';
  static const savedLabel = '저장된 결과 보기';
  static const freshLabel = '새로 분석하기';

  static String body(CatalogApp app) =>
      '${app.appName} 처리방침은 ${formatAnalyzedDate(app.analyzedAt)}에 분석해 둔 '
      '결과가 있어요. 기다리지 않고 바로 볼 수 있어요.';

  static const note = '그 뒤로 처리방침이 바뀌었을 수 있어요. 최신 내용이 궁금하면 새로 분석해 보세요.';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: AppText.of(20, weight: AppText.bold)),
        const SizedBox(height: AppSpacing.l),
        Text(body(app), style: AppText.of(15, color: AppColors.textDesc)),
        const SizedBox(height: AppSpacing.m),
        Text(note, style: AppText.of(13, color: AppColors.textMuted)),
        const SizedBox(height: AppSpacing.xxl),
        AppPrimaryButton(
          key: const ValueKey('reuse-saved'),
          label: savedLabel,
          onPressed: () => Navigator.of(context).pop(ReuseChoice.saved),
        ),
        const SizedBox(height: AppSpacing.m),
        TextButton(
          key: const ValueKey('reuse-fresh'),
          onPressed: () => Navigator.of(context).pop(ReuseChoice.fresh),
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: Text(
            freshLabel,
            style: AppText.of(
              16,
              weight: AppText.semiBold,
              color: AppColors.textBody,
            ),
          ),
        ),
      ],
    );
  }
}
