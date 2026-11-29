import 'package:flutter/material.dart';

import '../../api/analysis_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_primary_button.dart';
import '../../widgets/dongjeon_character.dart';

/// 분석 결과의 **임시** 화면. 결과 3탭(Figma `49:3306`)은 T21~T23에서 만들어요.
///
/// 임시 화면이어도 분석 날짜와 법률 자문이 아니라는 안내는 보여줘요.
class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key, required this.result});

  final AnalysisResult result;

  @override
  Widget build(BuildContext context) {
    final date = result.analyzedAt;
    String two(int n) => n.toString().padLeft(2, '0');
    return Scaffold(
      appBar: AppBar(backgroundColor: AppColors.background),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.screen),
          children: [
            Center(child: DongjeonCharacter(result.overall, size: 100)),
            const SizedBox(height: AppSpacing.xxl),
            Text(
              '${result.displayName} · 종합 ${result.overall.label}',
              textAlign: TextAlign.center,
              style: AppText.of(20, weight: AppText.bold),
            ),
            Text(
              '${result.category.label} · 분석 날짜 '
              '${date.year}.${two(date.month)}.${two(date.day)}',
              textAlign: TextAlign.center,
              style: AppText.of(14, color: AppColors.textMuted),
            ),
            const SizedBox(height: AppSpacing.xxl),
            for (final line in result.summary)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.m),
                child: Text(line, style: AppText.of(16)),
              ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              result.disclaimer,
              style: AppText.of(13, color: AppColors.textBody),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              '자세한 결과 화면은 준비 중이에요 (T21)',
              textAlign: TextAlign.center,
              style: AppText.of(13, color: AppColors.textMuted),
            ),
            const SizedBox(height: AppSpacing.m),
            AppPrimaryButton(
              label: '돌아가기',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
