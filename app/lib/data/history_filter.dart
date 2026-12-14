import '../api/analysis_result.dart';
import '../theme/risk_level.dart';
import 'analysis_history.dart';
import 'date_labels.dart';

/// 기록 필터 시트의 "기간" (Figma `43:1324`)
enum HistoryPeriod {
  all('전체'),
  thisMonth('이번달'),
  threeMonths('3개월 이내'),
  oneYear('1년 이내');

  const HistoryPeriod(this.label);

  final String label;

  bool contains(DateTime t, DateTime now) => switch (this) {
    all => true,
    thisMonth => t.year == now.year && t.month == now.month,
    threeMonths => !t.isBefore(DateTime(now.year, now.month - 3, now.day)),
    oneYear => !t.isBefore(DateTime(now.year - 1, now.month, now.day)),
  };
}

/// 필터 시트·둘러보기의 카테고리 칩 (최종 디자인 `272:10061`부터 "기타"도 있어요, T49)
const historyCategories = AppCategory.values;

/// 기록 화면의 필터. null은 "전체".
class HistoryFilter {
  const HistoryFilter({
    this.level,
    this.period = HistoryPeriod.all,
    this.category,
  });

  static const none = HistoryFilter();

  final RiskLevel? level;
  final HistoryPeriod period;
  final AppCategory? category;

  /// 위쪽 칩(등급)만으로 표현되면 false. 기간·카테고리를 골랐으면 "필터 적용" 화면(총 N건)이에요.
  bool get isDetailed => period != HistoryPeriod.all || category != null;

  /// "적용 중" 줄에 보여줄 조건 (예: "위험 · 3개월 이내"). "전체"인 조건은 빼요.
  String get summary => [
    ?level?.label,
    if (period != HistoryPeriod.all) period.label,
    ?category?.label,
  ].join(' · ');

  bool matches(HistoryRecord r, DateTime now) =>
      (level == null || r.overall == level) &&
      period.contains(r.savedAt, now) &&
      (category == null || r.category == category);

  List<HistoryRecord> apply(List<HistoryRecord> records, DateTime now) => [
    for (final r in records)
      if (matches(r, now)) r,
  ];

  HistoryFilter copyWith({
    RiskLevel? Function()? level,
    HistoryPeriod? period,
    AppCategory? Function()? category,
  }) => HistoryFilter(
    level: level != null ? level() : this.level,
    period: period ?? this.period,
    category: category != null ? category() : this.category,
  );

  @override
  bool operator ==(Object other) =>
      other is HistoryFilter &&
      other.level == level &&
      other.period == period &&
      other.category == category;

  @override
  int get hashCode => Object.hash(level, period, category);
}

/// 목록 묶음 (Figma `30:1753`)
enum HistoryGroup {
  today('오늘'),
  thisWeek('이번 주'),
  earlier('이전');

  const HistoryGroup(this.label);

  final String label;

  static HistoryGroup of(DateTime t, DateTime now) {
    if (!t.isBefore(dateOnly(now))) return today;
    if (!t.isBefore(startOfWeek(now))) return thisWeek;
    return earlier;
  }
}

/// 최근 것이 앞에 오도록 묶음별로 나눠요. 빈 묶음은 빠져요.
Map<HistoryGroup, List<HistoryRecord>> groupRecords(
  List<HistoryRecord> records,
  DateTime now,
) {
  final out = <HistoryGroup, List<HistoryRecord>>{};
  for (final r in records) {
    out.putIfAbsent(HistoryGroup.of(r.savedAt, now), () => []).add(r);
  }
  return {
    for (final g in HistoryGroup.values)
      if (out[g] != null) g: out[g]!,
  };
}

/// 행의 둘째 줄: 오늘이면 "쇼핑 · 오후 8:34", 아니면 "쇼핑 · 2026.11.18"
String historyCaption(HistoryRecord r, DateTime now) {
  final when = HistoryGroup.of(r.savedAt, now) == HistoryGroup.today
      ? koreanTime(r.savedAt)
      : dotDate(r.savedAt);
  // 이름도 종류도 모르는 기록 (Figma `269:7418`)
  final category = r.appName == null && r.category == AppCategory.etc
      ? '카테고리 없음'
      : r.category.label;
  return '$category · $when';
}
