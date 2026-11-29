/// 동종 앱 비교 규칙 (T13). 규칙 설명은 `docs/compare-rules.md`,
/// 참고 구현은 `data/scripts/compare.py`예요. 같은 입력에는 같은 결과가 나와야 해요.
library;

import 'dart:math' as math;

import '../api/analysis_result.dart';
import 'catalog.dart';

/// 카테고리 평균에 들어간 앱이 이보다 적으면 비교하지 않아요.
const minAverageApps = 3;

const _multipleMin = 1.95;
const _multipleTolerance = 0.05;
const _moreMin = 1.2;
const _lessMax = 0.8;

const metricNotFoundText = '약관에서 찾을 수 없어요';

enum CompareMetric {
  collectedItems(
    field: 'collected_items',
    title: '수집 항목 수',
    unit: '개',
    subject: '수집하는 항목이',
  ),
  thirdParty(
    field: 'third_party',
    title: '제 3자 제공 업체 수',
    unit: '곳',
    subject: '정보를 주는 회사가',
  );

  const CompareMetric({
    required this.field,
    required this.title,
    required this.unit,
    required this.subject,
  });

  /// 이 지표의 근거 항목. 약관에서 못 찾았으면 값을 보여주지 않아요.
  final String field;

  final String title;
  final String unit;

  /// 한 줄 요약의 주어
  final String subject;

  int valueOf(ResultMetrics metrics) => switch (this) {
    collectedItems => metrics.collectedItemCount,
    thirdParty => metrics.thirdPartyCount,
  };

  double? averageOf(CategoryAverage average) => switch (this) {
    collectedItems => average.collectedItemCount,
    thirdParty => average.thirdPartyCount,
  };
}

enum BadgeKind { multiple, more, similar, less }

class CompareBadge {
  const CompareBadge(this.kind, this.text, [this.times]);

  final BadgeKind kind;
  final String text;

  /// "평균의 N배"의 N. 다른 배지는 null이에요.
  final int? times;
}

/// 지표 카드 하나
class CompareCard {
  const CompareCard({
    required this.metric,
    required this.valueText,
    required this.averageText,
    this.badge,
    this.valueRatio,
    this.averageRatio,
  });

  final CompareMetric metric;

  /// "이 앱" 값. 비교할 수 없으면 [metricNotFoundText]
  final String valueText;

  /// 평균 값. 평균이 없으면 null
  final String? averageText;

  /// 비교할 수 없으면 배지와 막대가 모두 null이에요.
  final CompareBadge? badge;

  /// 막대 길이 (0~1). 큰 값이 1이에요.
  final double? valueRatio;
  final double? averageRatio;
}

class Comparison {
  const Comparison({required this.headline, required this.cards});

  /// 비교할 수 없을 때
  static const none = Comparison(headline: null, cards: []);

  /// 상단 한 줄 요약. null이면 "비교할 앱이 없어요"
  final String? headline;

  final List<CompareCard> cards;

  bool get comparable => headline != null;
}

/// 평균 표시: 소수 첫째 자리, `.0`이면 정수 (9.0 → "9", 1.25 → "1.3")
String formatAverage(double value) {
  final tenths = ((value + 1e-9) * 10).round();
  return tenths % 10 == 0 ? '${tenths ~/ 10}' : '${tenths / 10}';
}

CompareBadge compareBadge(int value, double average) {
  const similar = CompareBadge(BadgeKind.similar, '평균과 비슷해요');
  const more = CompareBadge(BadgeKind.more, '평균보다 많아요');
  if (average <= 0) return value <= 0 ? similar : more;
  final ratio = value / average;
  final times = ratio.round();
  // 부동소수점 오차(2.05 - 2 > 0.05)를 없애고 비교해요.
  final offset = ((ratio - times).abs() * 1e6).round() / 1e6;
  if (ratio >= _multipleMin && offset <= _multipleTolerance) {
    return CompareBadge(BadgeKind.multiple, '평균의 $times배', times);
  }
  if (ratio >= _moreMin) return more;
  if (ratio <= _lessMax) {
    return const CompareBadge(BadgeKind.less, '평균보다 적어요');
  }
  return similar;
}

/// 평균에서 얼마나 먼지. 배수 기준이라 2배와 1/2배가 같은 거리예요.
double averageGap(int value, double average) {
  if (average <= 0) return value > 0 ? double.infinity : 0;
  if (value <= 0) return double.infinity;
  return math.log(value / average).abs();
}

int _kindRank(BadgeKind kind) => switch (kind) {
  BadgeKind.multiple => 3,
  BadgeKind.more || BadgeKind.less => 2,
  BadgeKind.similar => 1,
};

/// 한 줄 요약에 쓸 지표를 고르는 점수: 배지 순위 → N → 평균에서 먼 정도
typedef _Score = (int, int, double);

bool _beats(_Score a, _Score b) {
  if (a.$1 != b.$1) return a.$1 > b.$1;
  if (a.$2 != b.$2) return a.$2 > b.$2;
  return a.$3 > b.$3;
}

String _headline(String category, CompareMetric metric, CompareBadge badge) {
  final head = '이 앱은 $category 앱 평균';
  return switch (badge.kind) {
    BadgeKind.multiple => '$head보다 ${metric.subject} ${badge.times}배 많아요.',
    BadgeKind.more => '$head보다 ${metric.subject} 많아요.',
    BadgeKind.less => '$head보다 ${metric.subject} 적어요.',
    BadgeKind.similar => '$head과 비슷해요.',
  };
}

bool _found(Map<String, dynamic> extracted, String field) {
  final fields = extracted['fields'];
  if (fields is! Map) return false;
  final entry = fields[field];
  return entry is Map && entry['found'] == true;
}

/// 결과 하나를 카테고리 평균과 견줘요.
Comparison compareWithAverage(
  AnalysisResult result,
  Map<AppCategory, CategoryAverage> averages,
) {
  final average = averages[result.category];
  if (result.category == AppCategory.etc ||
      average == null ||
      average.appCount < minAverageApps) {
    return Comparison.none;
  }
  final cards = <CompareCard>[];
  (_Score, CompareMetric, CompareBadge)? best;
  for (final metric in CompareMetric.values) {
    final mean = metric.averageOf(average);
    final averageText = mean == null
        ? null
        : '${formatAverage(mean)}${metric.unit}';
    // 못 찾은 항목의 0을 "적어요"로 보여주지 않아요.
    if (!_found(result.extracted, metric.field) || mean == null) {
      cards.add(
        CompareCard(
          metric: metric,
          valueText: metricNotFoundText,
          averageText: averageText,
        ),
      );
      continue;
    }
    final value = metric.valueOf(result.metrics);
    final badge = compareBadge(value, mean);
    final larger = math.max(value.toDouble(), mean);
    final top = larger == 0 ? 1.0 : larger;
    cards.add(
      CompareCard(
        metric: metric,
        valueText: '$value${metric.unit}',
        averageText: averageText,
        badge: badge,
        valueRatio: value / top,
        averageRatio: mean / top,
      ),
    );
    final score = (
      _kindRank(badge.kind),
      badge.times ?? 0,
      averageGap(value, mean),
    );
    // 완전히 같으면 앞 지표(수집 항목)를 써요.
    if (best == null || _beats(score, best.$1)) best = (score, metric, badge);
  }
  if (best == null) return Comparison(headline: null, cards: cards);
  return Comparison(
    headline: _headline(result.category.label, best.$2, best.$3),
    cards: cards,
  );
}
