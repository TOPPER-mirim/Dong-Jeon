import 'package:flutter/widgets.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../theme/risk_level.dart';
import '../../widgets/dongjeon_character.dart';
import 'home_texts.dart';

/// 보통·주의·위험 설명 카드
class SignalGuideCards extends StatelessWidget {
  const SignalGuideCards({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (index, entry) in homeSignalGuides.entries.indexed) ...[
          if (index > 0) const SizedBox(height: AppSpacing.l),
          _SignalGuideCard(level: entry.key, lines: entry.value),
        ],
      ],
    );
  }
}

class _SignalGuideCard extends StatelessWidget {
  const _SignalGuideCard({required this.level, required this.lines});

  final RiskLevel level;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    // 위험 카드만 어두운 바탕이에요.
    final dark = level == RiskLevel.danger;
    return Container(
      constraints: const BoxConstraints(minHeight: 130),
      padding: const EdgeInsets.fromLTRB(28, 24, 26, 24),
      decoration: BoxDecoration(
        color: dark ? AppColors.cardDark : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.m),
        boxShadow: const [
          BoxShadow(color: AppColors.cardShadow, blurRadius: 20),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  level.label,
                  style: AppText.title(
                    20,
                    color: dark
                        ? AppColors.textOnDark
                        : const Color(0xFF000000),
                  ),
                ),
                const SizedBox(height: AppSpacing.s),
                Text(
                  lines.join('\n'),
                  style: AppText.of(
                    15,
                    weight: AppText.medium,
                    color: dark ? AppColors.textOnDark : AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          DongjeonCharacter(level, size: 73),
        ],
      ),
    );
  }
}
