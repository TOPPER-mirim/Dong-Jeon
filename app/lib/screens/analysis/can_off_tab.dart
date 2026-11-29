import 'package:flutter/material.dart';

import '../../api/analysis_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_toggle.dart';
import '../../widgets/level_dot.dart';

/// 결과의 "이건 꺼도 돼요" 탭 (Figma `53:4493`): 전체 토글 카드 + 선택 항목 목록 + 동의 취소 방법
///
/// 고른 상태는 저장도 전송도 하지 않아요. 결과 화면이 메모리에만 들고 있어요.
class CanOffTab extends StatelessWidget {
  const CanOffTab({
    super.key,
    required this.result,
    required this.agreedIds,
    required this.onChanged,
  });

  static const guideText =
      '동의할 항목만 선택해 보세요. 이곳에서 선택한 내용은 저장되지 않아요. '
      '그러니 가입 화면으로 돌아가 항목을 직접 체크해 주세요.';
  static const allToggleLabel = '선택 항목 모두 동의';
  static const emptyTitle = '약관에서 선택 항목을 찾지 못했어요';
  static const emptyText = '가입 화면에 ‘선택’이라고 적힌 항목이 있는지 직접 확인해 보세요.';
  static const withdrawTitle = '이미 가입했다면';
  static const withdrawMissing = '동의를 취소하는 방법은 약관에서 찾을 수 없어요';

  static String headline(int count) => '선택 항목 $count개는\n꺼도 가입할 수 있어요!';

  static String counter(int agreed, int total) => '내가 동의하는 항목 $agreed/$total개';

  final AnalysisResult result;

  /// 동의하기로 고른 항목의 `id`
  final Set<String> agreedIds;

  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = result.optionalItems;
    final agreed = items.where((item) => agreedIds.contains(item.id)).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        40,
        AppSpacing.screen,
        AppSpacing.xxl,
      ),
      children: [
        if (items.isEmpty)
          const _EmptyCard()
        else ...[
          _HeadlineCard(
            count: items.length,
            allAgreed: agreed == items.length,
            onChanged: (value) =>
                onChanged(value ? {for (final item in items) item.id} : {}),
          ),
          const SizedBox(height: 36),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.ml),
              decoration: BoxDecoration(
                color: AppColors.sectionTint,
                borderRadius: BorderRadius.circular(AppRadius.s),
              ),
              child: Text(
                counter(agreed, items.length),
                style: AppText.of(17, color: AppColors.main, height: 1.2),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.m),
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
        const SizedBox(height: AppSpacing.xxxl),
        // 디자인에 자리가 없어서 목록 아래에 둬요.
        _WithdrawGuide(result.withdrawGuide),
      ],
    );
  }
}

BoxDecoration _cardDecoration() => BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.circular(AppRadius.m),
  boxShadow: const [BoxShadow(color: AppColors.cardShadow, blurRadius: 20)],
);

/// 전체 토글 + 선택 항목 개수 + 안내
class _HeadlineCard extends StatelessWidget {
  const _HeadlineCard({
    required this.count,
    required this.allAgreed,
    required this.onChanged,
  });

  final int count;

  /// 모두 골랐을 때만 전체 토글이 켜져요.
  final bool allAgreed;

  final ValueChanged<bool> onChanged;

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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
            child: Row(
              children: [
                MergeSemantics(
                  child: Semantics(
                    label: CanOffTab.allToggleLabel,
                    child: AppToggle(
                      key: const ValueKey('optional-all'),
                      value: allAgreed,
                      onChanged: onChanged,
                      scale: 1.3,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.l),
                Expanded(
                  child: Text(
                    CanOffTab.headline(count),
                    style: AppText.of(
                      20,
                      weight: AppText.bold,
                      color: AppColors.main,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          Text(
            CanOffTab.guideText,
            style: AppText.of(15, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// 끄기 항목 행 (Figma `53:4857`): 등급 · "선택", 제목, 설명, 토글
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
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.l,
        vertical: AppSpacing.xxl,
      ),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.dividerStrong)),
      ),
      child: MergeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      LevelDot(item.level),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        item.level.label,
                        style: AppText.of(
                          14,
                          weight: AppText.semiBold,
                          color: item.level.color,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.m),
                      Text(
                        '선택',
                        style: AppText.of(
                          14,
                          weight: AppText.medium,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s),
                  Text(
                    item.title,
                    style: AppText.of(17, weight: AppText.semiBold),
                  ),
                  Text(
                    item.desc,
                    style: AppText.of(
                      15,
                      weight: AppText.medium,
                      color: AppColors.textDesc,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xxl),
            AppToggle(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// 선택 항목이 하나도 없을 때. 없다고 단정하지 않고 직접 확인하라고 안내해요.
class _EmptyCard extends StatelessWidget {
  const _EmptyCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            CanOffTab.emptyTitle,
            style: AppText.of(17, weight: AppText.bold, color: AppColors.main),
          ),
          const SizedBox(height: AppSpacing.m),
          Text(
            CanOffTab.emptyText,
            style: AppText.of(15, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// 동의 철회 방법 (`withdraw_guide`). 약관에서 못 찾았으면 못 찾았다고 알려요.
class _WithdrawGuide extends StatelessWidget {
  const _WithdrawGuide(this.guide);

  final String? guide;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            CanOffTab.withdrawTitle,
            style: AppText.of(15, weight: AppText.semiBold),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            guide ?? CanOffTab.withdrawMissing,
            style: AppText.of(14, color: AppColors.textBody),
          ),
        ],
      ),
    );
  }
}
