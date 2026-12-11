import 'package:flutter/material.dart';

import '../../api/analysis_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../theme/risk_level.dart';
import '../../widgets/app_toggle.dart';
import '../../widgets/dongjeon_character.dart';
import '../../widgets/level_dot.dart';
import 'evidence_sheet.dart';

/// 끄기 추천 (`prompts/rules.md` 5-1절, T36). 결과 JSON에 새 값 없이 앱이 정해요.
typedef OffAdvice = ({bool recommend, String reason});

/// 이유 문구를 고르는 순서 (rules.md 5-1절 "이유 한 줄" 표)
const _reasonByField = [
  ('third_party', '내 정보가 다른 회사로 넘어가요.'),
  ('overseas_transfer', '내 정보가 해외로 옮겨져요.'),
  ('ads_marketing', '광고 문자·알림이 오거나, 내 기록이 광고에 쓰여요.'),
  ('location', '내 위치가 계속 쓰일 수 있어요.'),
];
const _reasonOther = "신호등이 '주의' 이상인 선택 항목이에요.";
const _reasonKeep = '이 기능을 쓸 때만 켜 두면 돼요.';
const _reasonTail = ' 꺼도 앱 기능은 그대로예요.';

/// R-OFF-01: 주의·위험, R-OFF-02: 제3자·국외·광고와 관련됨, R-OFF-90: 그 외 (추천 안 함)
OffAdvice offAdvice(OptionalItem item) {
  final risky =
      item.level == RiskLevel.danger || item.level == RiskLevel.caution;
  const sharing = {'third_party', 'overseas_transfer', 'ads_marketing'};
  final recommend = risky || item.relatedFields.any(sharing.contains);
  if (!recommend) return (recommend: false, reason: _reasonKeep);
  final reason = _reasonByField
      .where((e) => item.relatedFields.contains(e.$1))
      .map((e) => e.$2)
      .firstOrNull;
  return (recommend: true, reason: (reason ?? _reasonOther) + _reasonTail);
}

/// `동의 철회 방법`(`withdraw_guide`)을 문장 단위로 나눠 번호를 붙여요.
List<String> withdrawSteps(String guide) => [
  for (final s in guide.split(RegExp(r'(?<=[.!?])\s+')))
    if (s.trim().isNotEmpty) s.trim(),
];

/// "제3자 제공" → "'제3자 제공'으로", "보유 기간" → "'보유 기간'으로", "수집 목적" → "'수집 목적'으로"
String _quotedWithRo(String word) {
  final last = word.isEmpty ? 0 : word.codeUnitAt(word.length - 1);
  final isHangul = last >= 0xAC00 && last <= 0xD7A3;
  final jong = isHangul ? (last - 0xAC00) % 28 : 0;
  // 받침이 없거나 ㄹ 받침이면 '로'
  final ro = (jong == 0 || jong == 8) ? '로' : '으로';
  return "'$word'$ro";
}

/// 결과의 "이건 꺼도 돼요" 탭 (Figma `269:8031`, 하나 켰을 때 `277:4511`,
/// 근거 시트에서 왔을 때 `269:8195`, 선택 항목 0개 `269:8237`).
///
/// 모두 꺼진 상태에서 시작하고, 끄기를 추천하는 항목에는 배지와 이유를 붙여요.
/// 고른 상태는 저장도 전송도 하지 않아요. 결과 화면이 메모리에만 들고 있어요.
class CanOffTab extends StatelessWidget {
  const CanOffTab({
    super.key,
    required this.result,
    required this.agreedIds,
    required this.onChanged,
    required this.onShowSummary,
    this.focusField,
  });

  static const guideText =
      '모두 꺼진 상태에서 시작해요. 켤지 말지는 직접 골라요. '
      '여기서 고른 건 저장되지 않으니, 가입 화면에서 똑같이 체크해 주세요.';
  static const aiBadge = 'AI 추천';
  static const recommendBadge = '끄기 추천';
  static const reasonLabel = '추천 이유';
  static const turnOffAll = '모두 끄기';
  static const emptyTitle = '이 앱에는 끌 수 있는 항목이 없어요';
  static const emptyText = '동의 항목이 모두 필수예요.\n대신 어떤 정보를 가져가는지 요약에서 먼저 확인해 보세요.';
  static const emptyButton = '요약에서 확인하기';
  static const withdrawTitle = '이미 가입했나요? 동의 철회 방법';
  static const withdrawIntro = "약관에 적힌 '동의 철회 방법'을 쉽게 바꿨어요.";
  static const withdrawMissing = '동의를 취소하는 방법은 약관에서 찾을 수 없어요';
  static const withdrawEvidence = '근거 보기 ›';
  static const focusBack = '돌아가기';

  static String headline(int count) => '선택 항목 $count개는\n꺼도 가입할 수 있어요!';

  static String recommendLine(int count, int total) =>
      count == total ? '모두 꺼 두기를 추천해요' : '그중 $count개는 꺼 두기를 추천해요';

  static String counter(int agreed, int total) => '내가 켠 항목 $agreed/$total개';

  static String focusNotice(String fieldLabel) =>
      '근거 시트에서 ${_quotedWithRo(fieldLabel)} 왔어요';

  final AnalysisResult result;

  /// 켜기로 고른 항목의 `id`
  final Set<String> agreedIds;

  final ValueChanged<Set<String>> onChanged;

  /// 빈 화면의 "요약에서 확인하기", 안내 바의 "돌아가기"
  final VoidCallback onShowSummary;

  /// 근거 시트의 "꺼도 되는 항목 확인하기"로 왔을 때 그 카드의 항목. 관련 선택 항목만 보여줘요.
  final String? focusField;

  @override
  Widget build(BuildContext context) {
    final all = result.optionalItems;
    final focused = focusField == null
        ? const <OptionalItem>[]
        : [
            for (final item in all)
              if (item.relatedFields.contains(focusField)) item,
          ];
    // 관련 항목이 없으면 평소처럼 모두 보여줘요.
    final isFocus = focused.isNotEmpty;
    final items = isFocus ? focused : all;
    final agreed = all.where((item) => agreedIds.contains(item.id)).length;
    final recommended = all.where((item) => offAdvice(item).recommend).length;
    final focusLabel = isFocus
        ? result.cards
                  .where((c) => c.field == focusField)
                  .firstOrNull
                  ?.fieldLabel ??
              focusField!
        : null;

    final list = ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen,
        40,
        AppSpacing.screen,
        isFocus ? 96 : AppSpacing.xxl,
      ),
      children: [
        if (all.isEmpty)
          _EmptyCard(onShowSummary: onShowSummary)
        else ...[
          if (!isFocus) ...[
            _HeadlineCard(count: all.length, recommended: recommended),
            const SizedBox(height: 28),
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.sectionTint,
                        borderRadius: BorderRadius.circular(AppRadius.m),
                      ),
                      child: Text(
                        counter(agreed, all.length),
                        style: AppText.of(
                          17,
                          weight: AppText.semiBold,
                          color: AppColors.main,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.m),
                TextButton(
                  key: const ValueKey('optional-off-all'),
                  onPressed: agreed == 0 ? null : () => onChanged(const {}),
                  child: Text(
                    turnOffAll,
                    style: AppText.of(
                      15,
                      weight: AppText.semiBold,
                      color: agreed == 0 ? AppColors.textHint : AppColors.main,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          for (final item in items)
            _OptionalRow(
              key: ValueKey('optional-${item.id}'),
              item: item,
              value: agreedIds.contains(item.id),
              onChanged: (value) => onChanged(
                value
                    ? {...agreedIds, item.id}
                    : agreedIds.difference({item.id}),
              ),
            ),
        ],
        const SizedBox(height: AppSpacing.xxl),
        _WithdrawCard(result),
      ],
    );
    if (!isFocus) return list;
    return Stack(
      children: [
        list,
        Positioned(
          left: AppSpacing.screen,
          right: AppSpacing.screen,
          bottom: AppSpacing.xl,
          child: _FocusBar(
            text: focusNotice(focusLabel!),
            onBack: onShowSummary,
          ),
        ),
      ],
    );
  }
}

BoxDecoration _cardDecoration() => BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.circular(AppRadius.l),
  boxShadow: const [
    BoxShadow(color: Color(0x0F000000), offset: Offset(0, 2), blurRadius: 7),
  ],
);

/// 선택 항목 개수 + AI 추천 + 안내 (Figma `269:8043`)
class _HeadlineCard extends StatelessWidget {
  const _HeadlineCard({required this.count, required this.recommended});

  final int count;
  final int recommended;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.xxl,
        AppSpacing.xxl,
        22,
      ),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            CanOffTab.headline(count),
            style: AppText.of(
              20,
              weight: AppText.bold,
              color: AppColors.main,
              height: 28 / 20,
            ),
          ),
          if (recommended > 0) ...[
            const SizedBox(height: 14),
            Container(
              key: const ValueKey('optional-ai-recommend'),
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: AppSpacing.l,
              ),
              decoration: BoxDecoration(
                color: AppColors.numberBadge,
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
              child: Row(
                children: [
                  const _Pill(
                    text: CanOffTab.aiBadge,
                    color: AppColors.main,
                    height: 24,
                  ),
                  const SizedBox(width: AppSpacing.ml),
                  Expanded(
                    child: Text(
                      CanOffTab.recommendLine(recommended, count),
                      style: AppText.of(15, weight: AppText.bold, height: 1.2),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.l),
          Text(
            CanOffTab.guideText,
            style: AppText.of(15, color: AppColors.textBody, height: 23.5 / 15),
          ),
        ],
      ),
    );
  }
}

/// "AI 추천", "끄기 추천" 같은 작은 알약 배지
class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color, required this.height});

  final String text;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      // Container의 alignment를 쓰면 Wrap 안에서 한 줄을 다 차지해요.
      child: Center(
        widthFactor: 1,
        child: Text(
          text,
          style: AppText.of(
            12,
            weight: AppText.bold,
            color: AppColors.surface,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}

/// 주의 글자는 노랑이 흰 바탕에서 잘 안 보여서 디자인이 어두운 노랑을 써요 (`277:4418`).
Color _levelTextColor(RiskLevel level) =>
    level == RiskLevel.caution ? const Color(0xFF8A6A00) : level.color;

/// 끄기 항목 행 (Figma `277:4440`): 등급 · "선택" · 끄기 추천, 제목, 설명, 추천 이유, 토글
class _OptionalRow extends StatelessWidget {
  const _OptionalRow({
    super.key,
    required this.item,
    required this.value,
    required this.onChanged,
  });

  final OptionalItem item;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final advice = offAdvice(item);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        22,
        AppSpacing.l,
        AppSpacing.xxl,
      ),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.dividerStrong)),
      ),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.s,
                        runSpacing: AppSpacing.xs,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              LevelDot(item.level),
                              const SizedBox(width: AppSpacing.s),
                              Text(
                                item.level.label,
                                style: AppText.of(
                                  14,
                                  weight: AppText.semiBold,
                                  color: _levelTextColor(item.level),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '선택',
                            style: AppText.of(
                              14,
                              weight: AppText.medium,
                              color: AppColors.textMuted,
                            ),
                          ),
                          if (advice.recommend)
                            const _Pill(
                              text: CanOffTab.recommendBadge,
                              color: AppColors.textPrimary,
                              height: 22,
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.m),
                      Text(
                        item.title,
                        style: AppText.of(17, weight: AppText.semiBold),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        item.desc,
                        style: AppText.of(
                          15,
                          color: AppColors.textDesc,
                          height: 22.5 / 15,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.l),
                Padding(
                  padding: const EdgeInsets.only(top: 32),
                  child: AppToggle(value: value, onChanged: onChanged),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.l),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              decoration: BoxDecoration(
                color: AppColors.chip,
                borderRadius: BorderRadius.circular(AppSpacing.ml),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${CanOffTab.reasonLabel} ',
                      style: AppText.of(
                        14,
                        weight: AppText.bold,
                        height: 24 / 14,
                      ),
                    ),
                    TextSpan(text: advice.reason),
                  ],
                ),
                style: AppText.of(
                  14,
                  color: AppColors.textDesc,
                  height: 24 / 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 선택 항목이 하나도 없을 때 (Figma `269:8249`)
class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.onShowSummary});

  final VoidCallback onShowSummary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.xxl,
        AppSpacing.xxl,
        AppSpacing.xxl,
      ),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: DongjeonCharacter(RiskLevel.unknown, size: 115)),
          const SizedBox(height: AppSpacing.xl),
          Text(
            CanOffTab.emptyTitle,
            textAlign: TextAlign.center,
            style: AppText.of(18, weight: AppText.bold),
          ),
          const SizedBox(height: AppSpacing.m),
          Text(
            CanOffTab.emptyText,
            textAlign: TextAlign.center,
            style: AppText.of(15, color: AppColors.textDesc, height: 23.5 / 15),
          ),
          const SizedBox(height: AppSpacing.xl),
          OutlinedButton(
            onPressed: onShowSummary,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              side: const BorderSide(color: AppColors.main),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
            ),
            child: Text(
              CanOffTab.emptyButton,
              style: AppText.of(
                16,
                weight: AppText.semiBold,
                color: AppColors.main,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 동의 철회 방법 아코디언 (Figma `269:8099`). 처음엔 접혀 있어요.
class _WithdrawCard extends StatefulWidget {
  const _WithdrawCard(this.result);

  final AnalysisResult result;

  @override
  State<_WithdrawCard> createState() => _WithdrawCardState();
}

class _WithdrawCardState extends State<_WithdrawCard> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final guide = widget.result.withdrawGuide;
    final card = widget.result.cards
        .where((c) => c.field == 'withdrawal' && c.evidence.isNotEmpty)
        .firstOrNull;
    final body = AppText.of(15, color: AppColors.textDesc, height: 23.5 / 15);
    return Container(
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const ValueKey('withdraw-toggle'),
            borderRadius: BorderRadius.circular(AppRadius.l),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.screen),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      CanOffTab.withdrawTitle,
                      style: AppText.of(16, weight: AppText.bold, height: 1.2),
                    ),
                  ),
                  Icon(
                    _open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    color: AppColors.main,
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                0,
                AppSpacing.screen,
                AppSpacing.screen,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (guide == null)
                    Text(CanOffTab.withdrawMissing, style: body)
                  else ...[
                    Text(CanOffTab.withdrawIntro, style: body),
                    for (final (i, step) in withdrawSteps(guide).indexed) ...[
                      const SizedBox(height: AppSpacing.ml),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            margin: const EdgeInsets.only(top: 1),
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: AppColors.numberBadge,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${i + 1}',
                              textScaler: TextScaler.noScaling,
                              style: AppText.of(
                                12,
                                weight: AppText.bold,
                                color: AppColors.main,
                                height: 1,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.ml),
                          Expanded(child: Text(step, style: body)),
                        ],
                      ),
                    ],
                  ],
                  if (card != null) ...[
                    const SizedBox(height: AppSpacing.ml),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: InkWell(
                        key: const ValueKey('withdraw-evidence'),
                        onTap: () => showEvidenceSheet(
                          context,
                          card: card,
                          analyzedAt: widget.result.analyzedAt,
                          hasOptionalItems: false,
                        ),
                        child: Text(
                          CanOffTab.withdrawEvidence,
                          style: AppText.of(
                            15,
                            weight: AppText.semiBold,
                            color: AppColors.main,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 근거 시트에서 왔다는 안내 바 (Figma `284:15752`)
class _FocusBar extends StatelessWidget {
  const _FocusBar({required this.text, required this.onBack});

  final String text;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('optional-focus-bar'),
      padding: const EdgeInsets.only(left: AppSpacing.screen),
      decoration: BoxDecoration(
        color: AppColors.cardDark,
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: AppText.of(
                15,
                weight: AppText.semiBold,
                color: AppColors.textOnDark,
              ),
            ),
          ),
          TextButton(
            onPressed: onBack,
            style: TextButton.styleFrom(minimumSize: const Size(64, 54)),
            child: Text(
              CanOffTab.focusBack,
              style: AppText.of(
                15,
                weight: AppText.semiBold,
                color: AppColors.main,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
