import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../api/analysis_service.dart';
import '../../data/catalog.dart';
import '../../data/compare.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_icons.dart';

/// 결과의 "동종 앱 비교" 탭 (Figma `56:1398`): 카테고리 카드 + 한 줄 요약 + 지표 카드 2개
class CompareTab extends StatelessWidget {
  const CompareTab({
    super.key,
    required this.result,
    required this.averages,
    required this.onExplore,
  });

  static const subtitle = '미리 분석해 둔 앱의 평균과 견줘 본 결과예요.';
  static const noneTitle = '비교할 앱이 없어요';
  static const noneText = '이 결과는 다른 앱의 평균과 견줘 볼 수 없어요.';
  static const loadErrorTitle = '비교 데이터를 불러오지 못했어요';
  static const loadErrorText = '앱을 다시 켠 뒤에 확인해 주세요.';
  static const thisApp = '이 앱';
  static const average = '평균';

  static String title(AppCategory category) => '${category.label} 앱들과 비교했어요';

  static String exploreLabel(AppCategory category) =>
      '다른 ${category.label} 앱과 비교해 보기';

  final AnalysisResult result;

  /// 카테고리 평균. 결과 화면이 한 번만 읽어요.
  final Future<Map<AppCategory, CategoryAverage>> averages;

  /// "다른 ○○ 앱과 비교해 보기"를 눌렀을 때
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: averages,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _Body(
            children: [_Notice(title: loadErrorTitle, text: loadErrorText)],
          );
        }
        final data = snapshot.data;
        if (data == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final comparison = compareWithAverage(result, data);
        final headline = comparison.headline;
        if (headline == null) {
          return const _Body(
            children: [_Notice(title: noneTitle, text: noneText)],
          );
        }
        return _Body(
          children: [
            _CategoryCard(result.category),
            const SizedBox(height: 40),
            Text(headline, style: AppText.of(17, weight: AppText.semiBold)),
            _ExploreLink(
              label: exploreLabel(result.category),
              onTap: onExplore,
            ),
            const SizedBox(height: AppSpacing.xl),
            for (final (index, card) in comparison.cards.indexed) ...[
              if (index > 0) const SizedBox(height: AppSpacing.xl),
              _MetricCard(card, key: ValueKey('metric-${card.metric.field}')),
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

BoxDecoration _cardDecoration() => BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.circular(AppRadius.m),
  boxShadow: const [BoxShadow(color: AppColors.cardShadow, blurRadius: 20)],
);

/// 카테고리 아이콘 + "○○ 앱들과 비교했어요"
class _CategoryCard extends StatelessWidget {
  const _CategoryCard(this.category);

  final AppCategory category;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xxl,
      ),
      decoration: _cardDecoration(),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CategoryIcon(category),
          const SizedBox(width: AppSpacing.l),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  CompareTab.title(category),
                  style: AppText.of(
                    20,
                    weight: AppText.bold,
                    color: AppColors.main,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  CompareTab.subtitle,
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

class _CategoryIcon extends StatelessWidget {
  const _CategoryIcon(this.category);

  final AppCategory category;

  @override
  Widget build(BuildContext context) {
    // 디자인에는 쇼핑 아이콘만 있어요. 다른 카테고리는 임시 아이콘이에요.
    final Widget icon = switch (category) {
      AppCategory.shopping => SvgPicture.asset(AppIconAssets.categoryShopping),
      AppCategory.sns => const Icon(Icons.forum_rounded),
      AppCategory.game => const Icon(Icons.sports_esports_rounded),
      AppCategory.study => const Icon(Icons.school_rounded),
      AppCategory.etc => const Icon(Icons.apps_rounded),
    };
    return ExcludeSemantics(
      child: Container(
        width: 60,
        height: 60,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: AppColors.numberBadge,
          shape: BoxShape.circle,
        ),
        child: IconTheme(
          data: const IconThemeData(color: AppColors.main, size: 33),
          child: icon,
        ),
      ),
    );
  }
}

class _ExploreLink extends StatelessWidget {
  const _ExploreLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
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
  const _MetricCard(this.card, {super.key});

  final CompareCard card;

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
              if (badge != null) _Badge(badge),
            ],
          ),
          const SizedBox(height: 18),
          if (card.valueRatio == null) _MissingValue(card) else _Bars(card),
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
    // 디자인에는 "많아요(▲ 빨강)"만 있어요. 나머지는 docs/compare-rules.md의 가정이에요.
    final (color, quarterTurns) = switch (badge.kind) {
      BadgeKind.multiple || BadgeKind.more => (AppColors.red, 0),
      BadgeKind.less => (AppColors.main, 2),
      BadgeKind.similar => (AppColors.textMuted, null),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (quarterTurns != null) ...[
          RotatedBox(
            quarterTurns: quarterTurns,
            child: SvgPicture.asset(
              AppIconAssets.badgeTriangle,
              colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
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
    );
  }
}

TextStyle _thisAppStyle() => AppText.of(18, weight: AppText.bold, height: 1.3);

TextStyle _averageStyle() => AppText.of(
  18,
  weight: AppText.semiBold,
  color: AppColors.textMuted,
  height: 1.3,
);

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
          style: _thisAppStyle(),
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
          style: _averageStyle(),
          bar: _Bar(
            ratio: card.averageRatio!,
            color: AppColors.barAverage,
            trackColor: AppColors.barTrack,
          ),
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
  const _Bar({required this.ratio, required this.color, this.trackColor});

  final double ratio;
  final Color color;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.pill);
    return Container(
      height: 20,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(color: trackColor, borderRadius: radius),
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

/// 약관에서 못 찾은 지표: 막대 없이 글만 보여줘요.
class _MissingValue extends StatelessWidget {
  const _MissingValue(this.card);

  final CompareCard card;

  @override
  Widget build(BuildContext context) {
    final averageText = card.averageText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${CompareTab.thisApp}  ${card.valueText}',
          style: _thisAppStyle(),
        ),
        if (averageText != null) ...[
          const SizedBox(height: AppSpacing.l),
          Text('${CompareTab.average}  $averageText', style: _averageStyle()),
        ],
      ],
    );
  }
}

/// 비교할 수 없을 때의 안내 카드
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
