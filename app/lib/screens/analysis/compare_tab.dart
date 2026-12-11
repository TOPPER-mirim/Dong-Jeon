import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../api/analysis_service.dart';
import '../../data/catalog.dart';
import '../../data/compare.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/category_icon.dart';
import '../../widgets/dashed_border.dart';

/// 결과의 "동종 앱 비교" 탭 (Figma `269:5967`): 카테고리 카드 + 한 줄 요약 + 지표 카드 2개.
///
/// 비교할 앱이 없는 종류면 안내(`269:6149`)를 보여주고, 다른 종류를 고를 수 있어요(`269:6101`).
class CompareTab extends StatefulWidget {
  const CompareTab({
    super.key,
    required this.result,
    required this.averages,
    required this.category,
    required this.onPickCategory,
    required this.onExplore,
    required this.onShowSummary,
  });

  static const loadErrorTitle = '비교 데이터를 불러오지 못했어요';
  static const loadErrorText = '앱을 다시 켠 뒤에 확인해 주세요.';
  static const thisApp = '이 앱';
  static const average = '평균';
  static const noneText =
      '동전이 미리 분석해 둔 앱은 SNS·쇼핑·게임·학습 위주예요. '
      '다른 종류로 비교하거나, 분석된 앱을 둘러볼 수 있어요.';
  static const pickOtherLabel = '다른 종류로 비교하기';
  static const openExploreLabel = '둘러보기 열기';
  static const pickTitle = '어떤 종류의 앱인지 골라 주세요';
  static const pickText = '같은 종류 앱의 평균과 비교해 드려요.';
  static const notCompared = '비교 안함';
  static const nothingFound = '약관에서 비교할 내용을 찾지 못했어요.';

  static String title(AppCategory category, int appCount) =>
      '${category.label} 앱 $appCount개와 비교했어요';

  static String subtitle(DateTime? updatedAt) => updatedAt == null
      ? '미리 분석한 앱의 평균'
      : '미리 분석한 앱의 평균 · ${updatedAt.year}.'
            '${'${updatedAt.month}'.padLeft(2, '0')} 기준';

  static String noneTitle(AppCategory category) =>
      "아직 비교할 '${category.label}' 앱이 없어요";

  static String exploreLabel(AppCategory category) =>
      '다른 ${category.label} 앱과 비교해 보기';

  static String missingText(CompareMetric metric) => switch (metric) {
    CompareMetric.collectedItems => '약관에서 항목 수를 찾지 못해 비교하지 않았어요.',
    CompareMetric.thirdParty => '약관에서 업체 수를 찾지 못해 비교하지 않았어요.',
  };

  static String summaryLabel(CompareMetric metric) => switch (metric) {
    CompareMetric.collectedItems => '요약에서 수집 항목 보기',
    CompareMetric.thirdParty => '요약에서 제 3자 제공 보기',
  };

  final AnalysisResult result;

  /// 카테고리 평균. 결과 화면이 한 번만 읽어요.
  final Future<Map<AppCategory, CategoryAverage>> averages;

  /// 비교할 종류 (결과의 카테고리 또는 직접 고른 종류)
  final AppCategory category;

  /// 종류 고르기에서 하나를 골랐을 때
  final ValueChanged<AppCategory> onPickCategory;

  /// "다른 ○○ 앱과 비교해 보기"(그 종류), "둘러보기 열기"(null)를 눌렀을 때
  final ValueChanged<AppCategory?> onExplore;

  /// "요약에서 … 보기"를 눌렀을 때
  final VoidCallback onShowSummary;

  @override
  State<CompareTab> createState() => _CompareTabState();
}

class _CompareTabState extends State<CompareTab> {
  var _picking = false;

  @override
  Widget build(BuildContext context) {
    final category = widget.category;
    return FutureBuilder(
      future: widget.averages,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _Body(
            children: [
              _Notice(
                title: CompareTab.loadErrorTitle,
                text: CompareTab.loadErrorText,
              ),
            ],
          );
        }
        final data = snapshot.data;
        if (data == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (_picking) {
          return _Body(
            children: [
              _CategoryPicker(
                onPick: (picked) {
                  setState(() => _picking = false);
                  widget.onPickCategory(picked);
                },
              ),
            ],
          );
        }
        final comparison = compareWithAverage(
          widget.result,
          data,
          category: category,
        );
        if (comparison.cards.isEmpty) {
          return _Body(
            children: [
              _NoAppsCard(
                category: category,
                onPickOther: () => setState(() => _picking = true),
                onExplore: () => widget.onExplore(null),
              ),
            ],
          );
        }
        final headline = comparison.headline;
        return _Body(
          children: [
            if (headline != null) ...[
              _CategoryCard(category, data[category]!),
              const SizedBox(height: 40),
            ],
            Text(
              headline ?? CompareTab.nothingFound,
              style: AppText.of(17, weight: AppText.semiBold),
            ),
            _ArrowLink(
              label: CompareTab.exploreLabel(category),
              onTap: () => widget.onExplore(category),
            ),
            const SizedBox(height: AppSpacing.xl),
            for (final (index, card) in comparison.cards.indexed) ...[
              if (index > 0) const SizedBox(height: AppSpacing.xl),
              _MetricCard(
                card,
                key: ValueKey('metric-${card.metric.field}'),
                onShowSummary: widget.onShowSummary,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        40,
        AppSpacing.screen,
        AppSpacing.xxl,
      ),
      children: children,
    );
  }
}

BoxDecoration _cardDecoration({double radius = AppRadius.m}) => BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.circular(radius),
  boxShadow: const [BoxShadow(color: AppColors.cardShadow, blurRadius: 20)],
);

/// 카테고리 아이콘 + "○○ 앱 N개와 비교했어요"
class _CategoryCard extends StatelessWidget {
  const _CategoryCard(this.category, this.average);

  final AppCategory category;
  final CategoryAverage average;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xxl,
      ),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          CategoryBadge(category),
          const SizedBox(width: AppSpacing.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  CompareTab.title(category, average.appCount),
                  style: AppText.of(
                    20,
                    weight: AppText.bold,
                    color: AppColors.main,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  CompareTab.subtitle(average.updatedAt),
                  style: AppText.of(15, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 비교할 앱이 없을 때: 안내 + "다른 종류로 비교하기" + "둘러보기 열기"
class _NoAppsCard extends StatelessWidget {
  const _NoAppsCard({
    required this.category,
    required this.onPickOther,
    required this.onExplore,
  });

  final AppCategory category;
  final VoidCallback onPickOther;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 36, 20, 28),
      decoration: _cardDecoration(radius: AppRadius.l),
      child: Column(
        children: [
          CategoryBadge(category),
          const SizedBox(height: 18),
          Text(
            CompareTab.noneTitle(category),
            textAlign: TextAlign.center,
            style: AppText.of(22, weight: AppText.bold),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 276),
            child: Text(
              CompareTab.noneText,
              textAlign: TextAlign.center,
              style: AppText.of(16, color: AppColors.textMuted),
            ),
          ),
          const SizedBox(height: 38),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: OutlinedButton(
              onPressed: onPickOther,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.main,
                side: const BorderSide(color: AppColors.main),
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.m),
                ),
              ),
              child: Text(
                CompareTab.pickOtherLabel,
                textAlign: TextAlign.center,
                style: AppText.of(
                  17,
                  weight: AppText.bold,
                  color: AppColors.main,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          _ArrowLink(
            label: CompareTab.openExploreLabel,
            onTap: onExplore,
            alignment: Alignment.center,
          ),
        ],
      ),
    );
  }
}

/// 앱 종류 고르기 (Figma `269:6101`). 한 줄에 3칸이에요.
class _CategoryPicker extends StatelessWidget {
  const _CategoryPicker({required this.onPick});

  static const _columns = 3;
  static const _order = [
    AppCategory.sns,
    AppCategory.shopping,
    AppCategory.game,
    AppCategory.study,
    AppCategory.etc,
  ];

  final ValueChanged<AppCategory> onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 38),
      decoration: _cardDecoration(radius: AppRadius.l),
      child: Column(
        children: [
          Text(
            CompareTab.pickTitle,
            textAlign: TextAlign.center,
            style: AppText.of(22, weight: AppText.bold),
          ),
          Text(
            CompareTab.pickText,
            textAlign: TextAlign.center,
            style: AppText.of(16, color: AppColors.textMuted),
          ),
          const SizedBox(height: AppSpacing.xxxl),
          for (var row = 0; row < _order.length; row += _columns) ...[
            if (row > 0) const SizedBox(height: AppSpacing.ml),
            Row(
              children: [
                for (var i = row; i < row + _columns; i++) ...[
                  if (i > row) const SizedBox(width: AppSpacing.m),
                  Expanded(
                    child: i < _order.length
                        ? _CategoryTile(
                            _order[i],
                            onTap: () => onPick(_order[i]),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile(this.category, {required this.onTap});

  final AppCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Semantics(
      button: true,
      child: InkWell(
        key: ValueKey('pick-${category.name}'),
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.boxBorder),
            borderRadius: radius,
          ),
          child: Column(
            children: [
              CategoryBadge(category),
              const SizedBox(height: AppSpacing.s),
              Text(
                category.label,
                textAlign: TextAlign.center,
                style: AppText.of(14, weight: AppText.semiBold, height: 1.2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 파란 글 + `>` 링크
class _ArrowLink extends StatelessWidget {
  const _ArrowLink({
    required this.label,
    required this.onTap,
    this.alignment = Alignment.centerLeft,
  });

  final String label;
  final VoidCallback onTap;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label,
                    style: AppText.of(
                      15,
                      weight: AppText.semiBold,
                      color: AppColors.main,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                const ArrowRightIcon(color: AppColors.main),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 지표 카드: 제목 + 배지, "이 앱"·"평균" 막대
class _MetricCard extends StatelessWidget {
  const _MetricCard(this.card, {super.key, required this.onShowSummary});

  final CompareCard card;
  final VoidCallback onShowSummary;

  @override
  Widget build(BuildContext context) {
    final badge = card.badge;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.m,
            runSpacing: AppSpacing.xs,
            children: [
              Text(
                card.metric.title,
                style: AppText.of(18, weight: AppText.bold, height: 1.3),
              ),
              if (badge != null) _Badge(badge) else const _NotComparedBadge(),
            ],
          ),
          if (card.valueRatio == null) ...[
            const SizedBox(height: AppSpacing.l),
            _MissingValue(card, onShowSummary: onShowSummary),
          ] else ...[
            const SizedBox(height: 18),
            _Bars(card),
          ],
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.badge);

  final CompareBadge badge;

  @override
  Widget build(BuildContext context) {
    final (color, background, icon) = switch (badge.kind) {
      BadgeKind.more => (
        AppColors.red,
        AppColors.badgeMore,
        AppIconAssets.badgeTriangle,
      ),
      BadgeKind.less => (
        AppColors.main,
        AppColors.badgeLess,
        AppIconAssets.badgeTriangleDown,
      ),
      BadgeKind.similar => (
        AppColors.textDesc,
        AppColors.badgeSimilar,
        AppIconAssets.badgeEqual,
      ),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 8, 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(icon),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              badge.text,
              style: AppText.of(
                14,
                weight: AppText.semiBold,
                color: color,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 약관에서 못 찾은 지표의 점선 배지 "비교 안함"
class _NotComparedBadge extends StatelessWidget {
  const _NotComparedBadge();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: const DashedBorderPainter(
        color: AppColors.textHint,
        radius: AppRadius.pill,
        strokeWidth: 1.2,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        child: Text(
          CompareTab.notCompared,
          style: AppText.of(
            14,
            weight: AppText.bold,
            color: AppColors.textBody,
            height: 1.3,
          ),
        ),
      ),
    );
  }
}

/// 두 막대의 시작과 끝이 맞도록 표로 그려요.
class _Bars extends StatelessWidget {
  const _Bars(this.card);

  final CompareCard card;

  @override
  Widget build(BuildContext context) {
    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: const {
        0: IntrinsicColumnWidth(),
        1: FlexColumnWidth(),
        2: IntrinsicColumnWidth(),
      },
      children: [
        _row(
          label: CompareTab.thisApp,
          style: AppText.of(18, weight: AppText.bold, height: 1.3),
          bar: _Bar(ratio: card.valueRatio!, color: AppColors.main),
          value: card.valueText,
        ),
        const TableRow(
          children: [
            SizedBox(height: AppSpacing.l),
            SizedBox.shrink(),
            SizedBox.shrink(),
          ],
        ),
        _row(
          label: CompareTab.average,
          style: AppText.of(
            18,
            weight: AppText.semiBold,
            color: AppColors.textMuted,
            height: 1.3,
          ),
          bar: _Bar(ratio: card.averageRatio!, color: AppColors.barAverage),
          value: card.averageText!,
        ),
      ],
    );
  }

  TableRow _row({
    required String label,
    required TextStyle style,
    required Widget bar,
    required String value,
  }) {
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: AppSpacing.xxl),
          child: Text(label, style: style),
        ),
        bar,
        Padding(
          padding: const EdgeInsets.only(left: AppSpacing.l),
          child: Text(value, textAlign: TextAlign.right, style: style),
        ),
      ],
    );
  }
}

/// 높이 20의 막대. 길이는 칸 너비의 [ratio]배예요.
class _Bar extends StatelessWidget {
  const _Bar({required this.ratio, required this.color});

  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.pill);
    return Container(
      height: 20,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: AppColors.barTrack,
        borderRadius: radius,
      ),
      child: FractionallySizedBox(
        widthFactor: ratio.clamp(0, 1),
        heightFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, borderRadius: radius),
        ),
      ),
    );
  }
}

/// 약관에서 못 찾은 지표: 막대 없이 이유와 요약 링크를 보여줘요 (Figma `270:5357`).
class _MissingValue extends StatelessWidget {
  const _MissingValue(this.card, {required this.onShowSummary});

  final CompareCard card;
  final VoidCallback onShowSummary;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          CompareTab.missingText(card.metric),
          style: AppText.of(
            16,
            weight: AppText.semiBold,
            color: AppColors.textMuted,
            height: 1.3,
          ),
        ),
        const SizedBox(height: AppSpacing.l),
        _ArrowLink(
          label: CompareTab.summaryLabel(card.metric),
          onTap: onShowSummary,
        ),
      ],
    );
  }
}

/// 평균을 읽지 못했을 때의 안내 카드
class _Notice extends StatelessWidget {
  const _Notice({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: AppText.of(17, weight: AppText.bold, color: AppColors.main),
          ),
          const SizedBox(height: AppSpacing.m),
          Text(text, style: AppText.of(15, color: AppColors.textMuted)),
        ],
      ),
    );
  }
}
