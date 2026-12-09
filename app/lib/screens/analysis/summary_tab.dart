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

/// 주의·위험 카드 (목록 위에 펼쳐 보여주는 것)
bool isAttention(RiskLevel level) =>
    level == RiskLevel.danger || level == RiskLevel.caution;

/// 종합 카드의 "꼭 알아야 할 것" 최대 줄 수
const maxHighlights = 3;

/// 종합 카드의 "꼭 알아야 할 것" (대회 피드백 2026-12-09: 특이사항만 부각, 모든 내용 요약은 불필요, T35).
///
/// 결과의 `summary`(LLM 3줄)를 그대로 쓰지 않고 카드에서 바로 만들어요. LLM 요약에는
/// "약관을 꼼꼼히 읽어보세요" 같은 일반 문장이 섞여서 특이사항이 묻혔어요.
/// 1) 위험·주의 카드 제목 (카드가 이미 위험 → 주의 순서) 2) 선택 항목 수 3) 찾지 못한 항목 수. 최대 3줄.
List<String> highlightLines(AnalysisResult result) {
  final unknown = result.levelCounts[RiskLevel.unknown] ?? 0;
  final extra = <String>[
    if (result.optionalCount > 0)
      '선택 항목 ${result.optionalCount}개는 꺼도 가입할 수 있어요',
    if (unknown > 0) '약관에서 찾지 못한 항목이 $unknown개 있어요',
  ];
  final attention = [
    for (final c in result.cards)
      if (isAttention(c.level)) c.title,
  ];
  if (attention.isEmpty) {
    return [SummaryTab.noAttentionLine, ...extra].take(maxHighlights).toList();
  }
  // 특이사항을 먼저 채우되, 덧붙일 안내가 있으면 한 자리는 남겨요.
  final room = maxHighlights - (extra.isEmpty ? 0 : 1);
  return [...attention.take(room), ...extra].take(maxHighlights).toList();
}

/// 결과의 요약 탭 (Figma `49:3306`): 종합 카드 + 항목별 신호등.
/// 위험·주의만 펼쳐 보여주고 보통·확인 불가는 접어 둬요 (T35, `docs/design-map.md` 확인할 것).
class SummaryTab extends StatefulWidget {
  const SummaryTab({
    super.key,
    required this.result,
    required this.onShowOptionalItems,
  });

  static const highlightTitle = '꼭 알아야 할 것';
  static const noAttentionLine = '크게 조심할 내용은 찾지 못했어요';
  static const noAttentionRow = '주의하거나 위험한 항목은 없어요';
  static String showRestLabel(int count) => '나머지 $count개 항목 보기';
  static const hideRestLabel = '나머지 항목 접기';

  final AnalysisResult result;

  /// 근거 시트에서 "꺼도 되는 항목 확인하기"를 눌렀을 때
  final VoidCallback onShowOptionalItems;

  @override
  State<SummaryTab> createState() => _SummaryTabState();
}

class _SummaryTabState extends State<SummaryTab> {
  var _showRest = false;

  AnalysisResult get result => widget.result;

  Future<void> _openEvidence(BuildContext context, SignalCard card) async {
    final showOptional = await showEvidenceSheet(
      context,
      card: card,
      analyzedAt: result.analyzedAt,
      hasOptionalItems: result.optionalItems.isNotEmpty,
    );
    if (showOptional == true && context.mounted) widget.onShowOptionalItems();
  }

  Widget _row(BuildContext context, SignalCard card) => SignalRow(
    key: ValueKey('signal-${card.field}'),
    level: card.level,
    fieldLabel: card.fieldLabel,
    title: card.title,
    // 확인 불가는 보여줄 원문이 없어서 시트를 열지 않아요.
    onTap: card.level == RiskLevel.unknown
        ? null
        : () => _openEvidence(context, card),
  );

  @override
  Widget build(BuildContext context) {
    // 카드는 이미 정렬돼 와요(위험 → 주의 → 보통 → 확인 불가). 순서를 바꾸지 않아요.
    final attention = [
      for (final c in result.cards)
        if (isAttention(c.level)) c,
    ];
    final rest = [
      for (final c in result.cards)
        if (!isAttention(c.level)) c,
    ];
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
              if (attention.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: AppSpacing.m,
                  ),
                  child: Text(
                    SummaryTab.noAttentionRow,
                    style: AppText.of(16, weight: AppText.semiBold),
                  ),
                ),
              for (final card in attention) _row(context, card),
              if (rest.isNotEmpty) ...[
                Align(
                  child: TextButton.icon(
                    key: const ValueKey('signal-rest-toggle'),
                    onPressed: () => setState(() => _showRest = !_showRest),
                    icon: Icon(
                      _showRest ? Icons.expand_less : Icons.expand_more,
                      color: AppColors.textMuted,
                    ),
                    label: Text(
                      _showRest
                          ? SummaryTab.hideRestLabel
                          : SummaryTab.showRestLabel(rest.length),
                      style: AppText.of(
                        14,
                        weight: AppText.semiBold,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
                if (_showRest)
                  for (final card in rest) _row(context, card),
              ],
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
                  SummaryTab.highlightTitle,
                  style: AppText.of(
                    16,
                    weight: AppText.semiBold,
                    color: AppColors.textBody,
                  ),
                ),
                for (final (index, line) in highlightLines(result).indexed) ...[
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
