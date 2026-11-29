import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../api/analysis_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../theme/risk_level.dart';
import '../../widgets/dongjeon_character.dart';
import '../../widgets/signal_row.dart';
import '../home/home_assets.dart';
import '../home/home_section.dart';
import 'evidence_sheet.dart';

/// 화면에 보여줄 분석 날짜. 예: `2026.11.27`
String formatAnalyzedDate(DateTime date) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${date.year}.${two(date.month)}.${two(date.day)}';
}

/// 집계 문구. 0개인 등급도 보여줘요 (docs/api.md `level_counts`).
String levelCountText(int shownCount, Map<RiskLevel, int> counts) {
  const order = [
    RiskLevel.danger,
    RiskLevel.caution,
    RiskLevel.normal,
    RiskLevel.unknown,
  ];
  final parts = [
    for (final level in order) '${level.label} ${counts[level] ?? 0}',
  ];
  return '$shownCount개 항목 중 ${parts.join(' · ')}';
}

/// 결과의 요약 탭 (Figma `49:3306`): 종합 카드 + 항목별 신호등
class SummaryTab extends StatelessWidget {
  const SummaryTab({
    super.key,
    required this.result,
    required this.onShowOptionalItems,
  });

  final AnalysisResult result;

  /// 근거 시트에서 "꺼도 되는 항목 확인하기"를 눌렀을 때
  final VoidCallback onShowOptionalItems;

  Future<void> _openEvidence(BuildContext context, SignalCard card) async {
    final showOptional = await showEvidenceSheet(
      context,
      card: card,
      analyzedAt: result.analyzedAt,
      hasOptionalItems: result.optionalItems.isNotEmpty,
    );
    if (showOptional == true && context.mounted) onShowOptionalItems();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        40,
        AppSpacing.screen,
        AppSpacing.xxl,
      ),
      children: [
        _OverallCard(result),
        const SizedBox(height: 48),
        HomeSection(
          title: '항목별 신호등',
          leading: SvgPicture.asset(HomeAssets.signalDots),
          // 디자인: 제목표 → 6 → 집계 문구 → 16 → 목록
          gap: AppSpacing.s,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: Text(
                  levelCountText(result.shownCount, result.levelCounts),
                  style: AppText.of(
                    14,
                    weight: AppText.medium,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              // 카드는 이미 정렬돼 와요. 순서를 바꾸지 않아요.
              for (final card in result.cards)
                SignalRow(
                  key: ValueKey('signal-${card.field}'),
                  level: card.level,
                  fieldLabel: card.fieldLabel,
                  title: card.title,
                  // 확인 불가는 보여줄 원문이 없어서 시트를 열지 않아요.
                  onTap: card.level == RiskLevel.unknown
                      ? null
                      : () => _openEvidence(context, card),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 종합 카드: 캐릭터, 종합 위험도, 카테고리 · 분석 날짜, 3줄 요약
class _OverallCard extends StatelessWidget {
  const _OverallCard(this.result);

  final AnalysisResult result;

  @override
  Widget build(BuildContext context) {
    final level = result.overall;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.m),
        boxShadow: const [
          BoxShadow(color: AppColors.cardShadow, blurRadius: 20),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DongjeonCharacter(level, size: 100),
              const SizedBox(width: 22),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '종합 위험도',
                      style: AppText.of(
                        14,
                        weight: AppText.semiBold,
                        color: AppColors.textBody,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      level.label,
                      style: AppText.title(20, color: level.color),
                    ),
                    const SizedBox(height: AppSpacing.m),
                    Text(
                      '${result.category.label} · '
                      '${formatAnalyzedDate(result.analyzedAt)}',
                      style: AppText.of(
                        16,
                        weight: AppText.medium,
                        color: AppColors.textBody,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '3줄 요약',
                  style: AppText.of(
                    16,
                    weight: AppText.semiBold,
                    color: AppColors.textBody,
                  ),
                ),
                for (final (index, line) in result.summary.indexed) ...[
                  const SizedBox(height: AppSpacing.m),
                  _SummaryLine(number: index + 1, level: level, text: line),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.number,
    required this.level,
    required this.text,
  });

  final int number;
  final RiskLevel level;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 20,
          height: 20,
          // 첫 줄(높이 24)의 가운데에 맞춰요.
          margin: const EdgeInsets.only(top: AppSpacing.xxs),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: level.color, shape: BoxShape.circle),
          child: Text(
            '$number',
            textScaler: TextScaler.noScaling,
            style: AppText.of(
              14,
              weight: AppText.semiBold,
              color: AppColors.surface,
              height: 1,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.ml),
        Expanded(
          child: Text(text, style: AppText.of(16, weight: AppText.semiBold)),
        ),
      ],
    );
  }
}
