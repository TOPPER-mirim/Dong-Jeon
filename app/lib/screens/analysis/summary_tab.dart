import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../api/analysis_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../theme/risk_level.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/dongjeon_character.dart';
import '../../widgets/level_dot.dart';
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

/// 주의·위험 카드
bool isAttention(RiskLevel level) =>
    level == RiskLevel.danger || level == RiskLevel.caution;

/// 종합 카드의 "꼭 알아야 할 것" 상자에 올릴 카드 (Figma `284:15120`).
///
/// 디자인에는 위험만 올라가요. 위험이 없고 주의만 있으면 주의를 올려요
/// (디자인에 없는 경우, `docs/design-map.md` 확인할 것). 둘 다 없으면 빈 목록.
List<SignalCard> mustKnowCards(AnalysisResult result) {
  final danger = [
    for (final c in result.cards)
      if (c.level == RiskLevel.danger) c,
  ];
  if (danger.isNotEmpty) return danger;
  return [
    for (final c in result.cards)
      if (c.level == RiskLevel.caution) c,
  ];
}

/// "꼭 알아야 할 것" 행의 둘째 줄. 근거 시트 맨 아래 안내(`note`)를 짧게 줄여요.
String? shortNote(String? note) {
  if (note == null) return null;
  if (note.contains('선택 동의')) return '선택 동의라 꺼도 가입할 수 있어요';
  if (note.contains('법에서 정한')) return '법에서 정한 보관이라 끌 수 없어요';
  if (note.contains('필수')) return '필수 항목이라 끌 수 없어요';
  if (note.contains('예외')) return '예외가 있어요';
  return null;
}

/// 종합 카드의 "3줄 요약" 최대 줄 수
const maxHighlights = 3;

/// 종합 카드의 "3줄 요약" (대회 피드백 2026-12-09: 특이사항만 부각, T35. 제목은 Figma `284:14977`).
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

/// 결과의 요약 탭 (Figma `284:14945` 위험 있음, `284:15575` 위험·주의 없음, `284:15240` 펼침).
/// 종합 카드(3줄 요약 + 꼭 알아야 할 것) 아래 항목별 신호등은 집계만 보이고,
/// "꼭 알아야 할 것"에 올린 카드를 뺀 나머지는 모두 접어 둬요.
class SummaryTab extends StatefulWidget {
  const SummaryTab({
    super.key,
    required this.result,
    required this.onShowOptionalItems,
    this.nameForm,
  });

  /// 이름을 찾지 못한 앱의 종합 카드 아래 줄 (Figma `269:8002`)
  static const unnamedCaption = '이름을 찾지 못한 앱';

  static const highlightTitle = '3줄 요약';
  static const mustKnowTitle = '꼭 알아야 할 것';
  static const noAttentionLine = '크게 조심할 내용은 찾지 못했어요';
  static const allClearTitle = '위험·주의 항목이 없어요';
  static const allClearBody = '서비스에 필요한 정보만 받는 앱이에요.';
  static const allClearOptional = ' 그래도 선택 항목은 꺼도 가입할 수 있어요.';
  static const allClearLink = '이건 꺼도 돼요 보기';
  static String showRestLabel(int count) => '나머지 $count개 항목 펼치기';
  static const hideRestLabel = '나머지 항목 접기';

  final AnalysisResult result;

  /// 근거 시트의 "꺼도 되는 항목 확인하기"(그 카드의 항목과 함께),
  /// "이건 꺼도 돼요 보기"(null)를 눌렀을 때
  final ValueChanged<String?> onShowOptionalItems;

  /// 종합 카드 안에 넣는 앱 이름 입력 (T45). null이면 넣지 않아요.
  final Widget? nameForm;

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
    if (showOptional == true && context.mounted) {
      widget.onShowOptionalItems(card.field);
    }
  }

  Widget _row(BuildContext context, SignalCard card) => SignalRow(
    key: ValueKey('signal-${card.field}'),
    level: card.level,
    fieldLabel: card.fieldLabel,
    title: card.title,
    onTap: () => _openEvidence(context, card),
  );

  @override
  Widget build(BuildContext context) {
    final mustKnow = mustKnowCards(result);
    // 카드는 이미 정렬돼 와요(위험 → 주의 → 보통 → 확인 불가). 순서를 바꾸지 않아요.
    final rest = [
      for (final c in result.cards)
        if (!mustKnow.contains(c)) c,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        40,
        AppSpacing.screen,
        AppSpacing.xxl,
      ),
      children: [
        _OverallCard(
          result,
          mustKnow: mustKnow,
          onOpen: (card) => _openEvidence(context, card),
          onShowOptionalItems: () => widget.onShowOptionalItems(null),
          nameForm: widget.nameForm,
        ),
        // 디자인: 종합 카드 → 42 → 항목별 신호등
        const SizedBox(height: 42),
        HomeSection(
          title: '항목별 신호등',
          leading: SvgPicture.asset(HomeAssets.signalDots),
          // 디자인: 제목표 → 6 → 집계 문구 → 24 → 펼치기 버튼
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
              if (rest.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xxl),
                _RestToggle(
                  expanded: _showRest,
                  count: rest.length,
                  onPressed: () => setState(() => _showRest = !_showRest),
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

/// "나머지 N개 항목 펼치기" 버튼 (Figma `284:15087`)
class _RestToggle extends StatelessWidget {
  const _RestToggle({
    required this.expanded,
    required this.count,
    required this.onPressed,
  });

  final bool expanded;
  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      key: const ValueKey('signal-rest-toggle'),
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: _restBackground,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              expanded
                  ? SummaryTab.hideRestLabel
                  : SummaryTab.showRestLabel(count),
              style: AppText.of(
                16,
                weight: AppText.semiBold,
                color: AppColors.tabTextOn,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          Icon(
            expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
            size: 22,
            color: AppColors.main,
          ),
        ],
      ),
    );
  }
}

const _restBackground = Color(0xFFF2F4F6);

/// 종합 카드: 캐릭터, 종합 위험도, 카테고리 · 분석 날짜, 3줄 요약, 꼭 알아야 할 것
class _OverallCard extends StatelessWidget {
  const _OverallCard(
    this.result, {
    required this.mustKnow,
    required this.onOpen,
    required this.onShowOptionalItems,
    this.nameForm,
  });

  final AnalysisResult result;
  final Widget? nameForm;
  final List<SignalCard> mustKnow;
  final ValueChanged<SignalCard> onOpen;
  final VoidCallback onShowOptionalItems;

  @override
  Widget build(BuildContext context) {
    final level = result.overall;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.xxl,
        AppSpacing.screen,
        AppSpacing.screen,
      ),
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
              const SizedBox(width: AppSpacing.xs),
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
                      '${result.appName == null ? SummaryTab.unnamedCaption : result.category.label} · '
                      '${formatAnalyzedDate(result.analyzedAt)}',
                      style: AppText.of(
                        // 이름이 없으면 글이 길어서 시안대로 작게 (Figma `269:8002`)
                        result.appName == null ? 14 : 16,
                        weight: AppText.medium,
                        color: AppColors.textBody,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (nameForm case final form?) ...[
            const SizedBox(height: AppSpacing.xxl),
            const Divider(height: 1, color: AppColors.dividerStrong),
            const SizedBox(height: 18),
            form,
            const SizedBox(height: AppSpacing.xxl),
            const Divider(height: 1, color: AppColors.dividerStrong),
          ],
          const SizedBox(height: AppSpacing.xl),
          // 디자인: 3줄 요약은 카드 안쪽에서 12 더 들어가요 (32 - 20).
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  SummaryTab.highlightTitle,
                  style: AppText.of(
                    16,
                    weight: AppText.medium,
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
          const SizedBox(height: 22),
          if (mustKnow.isNotEmpty)
            _MustKnowBox(cards: mustKnow, onOpen: onOpen)
          else
            _AllClearBox(
              hasOptionalItems: result.optionalItems.isNotEmpty,
              onShowOptionalItems: onShowOptionalItems,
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
          child: Text(text, style: AppText.of(16, weight: AppText.medium)),
        ),
      ],
    );
  }
}

/// 상자 색. 위험은 디자인(`284:15120`), 주의는 같은 짜임에 노랑으로 맞춘 가정이에요.
({Color background, Color divider, Color title}) _mustKnowColors(
  RiskLevel level,
) => switch (level) {
  RiskLevel.danger => (
    background: const Color(0xFFFFF5F7),
    divider: const Color(0xFFFFD9E0),
    title: const Color(0xFFE0193A),
  ),
  _ => (
    background: const Color(0xFFFFFCE8),
    divider: const Color(0xFFFFF1A8),
    title: const Color(0xFFB89A00),
  ),
};

/// "꼭 알아야 할 것" 상자 (Figma `284:15120`). 행을 누르면 근거 시트가 열려요.
class _MustKnowBox extends StatelessWidget {
  const _MustKnowBox({required this.cards, required this.onOpen});

  final List<SignalCard> cards;
  final ValueChanged<SignalCard> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = _mustKnowColors(cards.first.level);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, AppSpacing.m),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.xxs),
            child: Text(
              SummaryTab.mustKnowTitle,
              style: AppText.of(15, weight: AppText.bold, color: colors.title),
            ),
          ),
          for (final (index, card) in cards.indexed)
            _MustKnowRow(
              card: card,
              divider: index < cards.length - 1 ? colors.divider : null,
              onTap: () => onOpen(card),
            ),
        ],
      ),
    );
  }
}

class _MustKnowRow extends StatelessWidget {
  const _MustKnowRow({
    required this.card,
    required this.divider,
    required this.onTap,
  });

  final SignalCard card;

  /// 다음 행과 나누는 선 색. 마지막 행은 null
  final Color? divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final note = shortNote(card.note);
    return InkWell(
      key: ValueKey('must-know-${card.field}'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xxs,
          AppSpacing.l,
          AppSpacing.xxs,
          AppSpacing.l,
        ),
        decoration: BoxDecoration(
          border: divider == null
              ? null
              : Border(bottom: BorderSide(color: divider!)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      LevelDot(card.level, size: 10),
                      const SizedBox(width: AppSpacing.s),
                      Text(
                        card.level.label,
                        style: AppText.of(
                          15,
                          weight: AppText.semiBold,
                          color: card.level.color,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s),
                      Flexible(
                        child: Text(
                          card.fieldLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.of(
                            15,
                            weight: AppText.medium,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s),
                  Text(
                    card.title,
                    style: AppText.of(16, weight: AppText.semiBold),
                  ),
                  if (note != null) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      note,
                      style: AppText.of(14, color: AppColors.textDesc),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            const ArrowRightIcon(),
          ],
        ),
      ),
    );
  }
}

/// 위험·주의가 하나도 없을 때 (Figma `284:15691`)
class _AllClearBox extends StatelessWidget {
  const _AllClearBox({
    required this.hasOptionalItems,
    required this.onShowOptionalItems,
  });

  final bool hasOptionalItems;
  final VoidCallback onShowOptionalItems;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F8FF),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: AppColors.main,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 15,
                  color: AppColors.surface,
                ),
              ),
              const SizedBox(width: AppSpacing.m),
              Expanded(
                child: Text(
                  SummaryTab.allClearTitle,
                  style: AppText.of(15, weight: AppText.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            SummaryTab.allClearBody +
                (hasOptionalItems ? SummaryTab.allClearOptional : ''),
            style: AppText.of(14, color: AppColors.textDesc, height: 21.5 / 14),
          ),
          if (hasOptionalItems) ...[
            const SizedBox(height: AppSpacing.s),
            InkWell(
              key: const ValueKey('all-clear-optional'),
              onTap: onShowOptionalItems,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      SummaryTab.allClearLink,
                      style: AppText.of(
                        14,
                        weight: AppText.medium,
                        color: AppColors.main,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.main,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
