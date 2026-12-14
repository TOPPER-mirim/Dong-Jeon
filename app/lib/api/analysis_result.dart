/// 분석 결과 모델. 형식은 `docs/api.md` 3절(`docs/result.schema.json`)이 기준이에요.
///
/// 필수 필드가 없거나 타입이 다르면 [FormatException]을 던져요.
library;

import '../theme/risk_level.dart';
import 'legal_basis.dart';

export 'legal_basis.dart';

/// 앱이 읽을 수 있는 결과 형식 버전
const supportedSchemaVersion = '1.0';

enum AppCategory {
  sns('SNS'),
  shopping('쇼핑'),
  game('게임'),
  study('학습'),
  etc('기타');

  const AppCategory(this.label);

  final String label;

  static AppCategory fromCode(String code) =>
      AppCategory.values.asNameMap()[code] ?? AppCategory.etc;
}

/// 입력 종류. 이름은 `source_type` 값과 같아요.
enum SourceType { image, video, url, text }

class AnalysisResult {
  const AnalysisResult({
    required this.analyzedAt,
    required this.appName,
    required this.category,
    required this.sourceType,
    required this.overall,
    required this.overallRuleId,
    required this.summary,
    required this.levelCounts,
    required this.shownCount,
    required this.cards,
    required this.optionalItems,
    required this.optionalCount,
    required this.withdrawGuide,
    required this.metrics,
    required this.extracted,
    required this.disclaimer,
    this.json = const {},
  });

  /// `status: "ok"`인 결과 JSON을 읽어요.
  factory AnalysisResult.fromJson(Map<String, dynamic> json) {
    final counts = _object(json, 'level_counts');
    return AnalysisResult(
      analyzedAt: DateTime.parse(_value<String>(json, 'analyzed_at')),
      appName: _value<String?>(json, 'app_name'),
      category: AppCategory.fromCode(_value(json, 'category')),
      sourceType: _sourceType(_value(json, 'source_type')),
      overall: RiskLevel.fromCode(_value(json, 'overall')),
      overallRuleId: _value(json, 'overall_rule_id'),
      summary: _strings(json, 'summary'),
      levelCounts: {
        for (final level in RiskLevel.values)
          level: _value<int>(counts, level.name),
      },
      shownCount: _value(json, 'shown_count'),
      cards: _objects(json, 'cards', SignalCard.fromJson),
      optionalItems: _objects(json, 'optional_items', OptionalItem.fromJson),
      optionalCount: _value(json, 'optional_count'),
      withdrawGuide: _value<String?>(json, 'withdraw_guide'),
      metrics: ResultMetrics.fromJson(_object(json, 'metrics')),
      extracted: _object(json, 'extracted'),
      disclaimer: _value(json, 'disclaimer'),
      json: Map<String, dynamic>.unmodifiable(json),
    );
  }

  /// 분석한 날짜 (한국 날짜, 시각 없음)
  final DateTime analyzedAt;

  /// 모르면 null. 화면에서는 [displayName]을 써요.
  final String? appName;

  final AppCategory category;
  final SourceType sourceType;

  /// 종합 위험도
  final RiskLevel overall;

  final String overallRuleId;

  /// 3줄 요약
  final List<String> summary;

  /// 보여주는 카드 기준 등급별 개수. 0인 등급도 들어 있어요.
  final Map<RiskLevel, int> levelCounts;

  final int shownCount;

  /// 이미 정렬돼 있어요. 앱에서 순서를 바꾸지 않아요.
  final List<SignalCard> cards;

  final List<OptionalItem> optionalItems;
  final int optionalCount;
  final String? withdrawGuide;
  final ResultMetrics metrics;

  /// 추출 원본 (`prompts/schema.json`). 화면에 직접 쓰지 않아요.
  final Map<String, dynamic> extracted;

  /// 법률 자문이 아니라는 안내. 항상 보여줘요.
  final String disclaimer;

  /// [AnalysisResult.fromJson]에 넘긴 원본 JSON. 기록(T24)에 저장했다가 다시 열 때 써요.
  /// 직접 만든 결과는 비어 있어요.
  final Map<String, dynamic> json;

  String get displayName => appName ?? unnamedApp;

  /// 이름을 모르는 앱 (Figma `269:7418`)
  static const unnamedApp = '이름 없는 앱';

  /// 사용자가 넣은 이름·종류로 바꾼 결과 (T45). 원본 JSON도 같이 바꿔요.
  AnalysisResult renamed(String name, AppCategory category) => AnalysisResult(
    analyzedAt: analyzedAt,
    appName: name,
    category: category,
    sourceType: sourceType,
    overall: overall,
    overallRuleId: overallRuleId,
    summary: summary,
    levelCounts: levelCounts,
    shownCount: shownCount,
    cards: cards,
    optionalItems: optionalItems,
    optionalCount: optionalCount,
    withdrawGuide: withdrawGuide,
    metrics: metrics,
    extracted: extracted,
    disclaimer: disclaimer,
    json: json.isEmpty
        ? json
        : Map.unmodifiable({
            ...json,
            'app_name': name,
            'category': category.name,
          }),
  );
}

/// 항목별 신호등 행 + 근거 시트
class SignalCard {
  const SignalCard({
    required this.field,
    required this.fieldLabel,
    required this.level,
    required this.ruleId,
    required this.title,
    required this.reason,
    required this.note,
    required this.evidence,
  });

  factory SignalCard.fromJson(Map<String, dynamic> json) => SignalCard(
    field: _value(json, 'field'),
    fieldLabel: _value(json, 'field_label'),
    level: RiskLevel.fromCode(_value(json, 'level')),
    ruleId: _value(json, 'rule_id'),
    title: _value(json, 'title'),
    reason: _value(json, 'reason'),
    note: _value<String?>(json, 'note'),
    evidence: _objects(json, 'evidence', Evidence.fromJson),
  );

  final String field;
  final String fieldLabel;
  final RiskLevel level;
  final String ruleId;
  final String title;
  final String reason;
  final String? note;

  /// 확인 불가 카드는 비어 있어요.
  final List<Evidence> evidence;

  /// 관련 법 조항 (`prompts/rules.md` 8절). 결과 JSON이 아니라 앱의 고정 표에서 찾아요.
  LegalBasis? get legalBasis => LegalBasis.find(ruleId: ruleId, field: field);
}

/// 약관 원문 근거
class Evidence {
  const Evidence({required this.text, required this.article});

  factory Evidence.fromJson(Map<String, dynamic> json) => Evidence(
    text: _value(json, 'text'),
    article: _value<String?>(json, 'article'),
  );

  final String text;
  final String? article;
}

/// "이건 꺼도 돼요" 행
class OptionalItem {
  const OptionalItem({
    required this.id,
    required this.label,
    required this.level,
    required this.relatedFields,
    required this.title,
    required this.desc,
  });

  factory OptionalItem.fromJson(Map<String, dynamic> json) => OptionalItem(
    id: _value(json, 'id'),
    label: _value(json, 'label'),
    level: RiskLevel.fromCode(_value(json, 'level')),
    relatedFields: _strings(json, 'related_fields'),
    title: _value(json, 'title'),
    desc: _value(json, 'desc'),
  );

  final String id;
  final String label;
  final RiskLevel level;
  final List<String> relatedFields;
  final String title;
  final String desc;
}

/// 동종 앱 비교에 쓰는 지표
class ResultMetrics {
  const ResultMetrics({
    required this.collectedItemCount,
    required this.thirdPartyCount,
  });

  factory ResultMetrics.fromJson(Map<String, dynamic> json) => ResultMetrics(
    collectedItemCount: _value(json, 'collected_item_count'),
    thirdPartyCount: _value(json, 'third_party_count'),
  );

  final int collectedItemCount;
  final int thirdPartyCount;
}

T _value<T>(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (json.containsKey(key) && value is T) return value;
  // 값에는 약관 원문이 섞일 수 있어서 키 이름만 알려요.
  throw FormatException('결과의 "$key" 값이 없거나 형식이 달라요');
}

Map<String, dynamic> _object(Map<String, dynamic> json, String key) =>
    _value<Map<String, dynamic>>(json, key);

List<String> _strings(Map<String, dynamic> json, String key) {
  final list = _value<List<dynamic>>(json, key);
  if (list.every((e) => e is String)) {
    return List<String>.unmodifiable(list);
  }
  throw FormatException('결과의 "$key"는 문자열 목록이어야 해요');
}

List<T> _objects<T>(
  Map<String, dynamic> json,
  String key,
  T Function(Map<String, dynamic>) parse,
) {
  return List<T>.unmodifiable(
    _value<List<dynamic>>(json, key).map((e) {
      if (e is Map<String, dynamic>) return parse(e);
      throw FormatException('결과의 "$key"는 객체 목록이어야 해요');
    }),
  );
}

SourceType _sourceType(String code) {
  final type = SourceType.values.asNameMap()[code];
  if (type != null) return type;
  throw const FormatException('알 수 없는 source_type이에요');
}
