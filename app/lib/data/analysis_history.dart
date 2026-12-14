import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/analysis_result.dart';
import '../theme/risk_level.dart';

/// 분석이 끝난 결과를 기록에 남기는 함수. 남긴 기록의 id를 돌려줘요 (못 남기면 null).
typedef SaveAnalysisRecord = Future<String?> Function(AnalysisResult result);

/// 분석 화면이 결과를 받으면 한 번 불러요.
Future<String?> saveAnalysisRecord(AnalysisResult result) =>
    AnalysisHistoryStore.instance.add(result);

/// 이름 없는 기록에 사용자가 이름·종류를 넣는 함수 (T45)
typedef RenameAnalysisRecord =
    Future<void> Function(String id, String name, AppCategory category);

Future<void> renameAnalysisRecord(
  String id,
  String name,
  AppCategory category,
) => AnalysisHistoryStore.instance.rename(id, name, category);

/// 기록 한 건 (T24)
///
/// 저장하는 것 (`docs/design-map.md` "기록에 저장하는 것"):
/// 앱 이름, 카테고리, 종합 등급, 분석한 시각, 결과 화면을 다시 여는 데 필요한 결과 JSON.
/// 결과 JSON에서도 `extracted`의 근거 문장은 빼요 (`docs/api.md` 5절).
/// 캡처 이미지·영상·링크·붙여 넣은 원문은 결과에 들어 있지 않고 따로 저장하지도 않아요.
@immutable
class HistoryRecord {
  const HistoryRecord({
    required this.id,
    required this.savedAt,
    required this.appName,
    required this.category,
    required this.overall,
    required this.resultJson,
  });

  factory HistoryRecord.fromResult(AnalysisResult result, DateTime now) {
    return HistoryRecord(
      id: now.microsecondsSinceEpoch.toString(),
      savedAt: now,
      appName: result.appName,
      category: result.category,
      overall: result.overall,
      resultJson: stripForStorage(result.json),
    );
  }

  factory HistoryRecord.fromJson(Map<String, dynamic> json) => HistoryRecord(
    id: json['id'] as String,
    savedAt: DateTime.parse(json['saved_at'] as String),
    appName: json['app_name'] as String?,
    category: AppCategory.fromCode(json['category'] as String? ?? 'etc'),
    overall: RiskLevel.fromCode(json['overall'] as String?),
    resultJson: (json['result'] as Map).cast<String, dynamic>(),
  );

  final String id;

  /// 분석이 끝난 시각 (기기 시간)
  final DateTime savedAt;
  final String? appName;
  final AppCategory category;
  final RiskLevel overall;

  /// 결과 화면을 다시 여는 데 쓰는 결과 JSON (근거 문장을 뺀 것)
  final Map<String, dynamic> resultJson;

  String get displayName => appName ?? AnalysisResult.unnamedApp;

  /// 저장된 결과로 결과 화면을 열어요. 형식이 맞지 않으면 null.
  AnalysisResult? toResult() {
    try {
      return AnalysisResult.fromJson(resultJson);
    } on FormatException {
      return null;
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'saved_at': savedAt.toIso8601String(),
    'app_name': appName,
    'category': category.name,
    'overall': overall.name,
    'result': resultJson,
  };
}

/// 결과 JSON에서 기기에 남기지 않을 것을 뺀 사본.
/// `extracted.fields.*.evidence`(추출 단계의 근거 문장)를 비워요.
/// 카드의 근거(`cards[].evidence`)는 근거 시트에 필요해서 남겨요.
Map<String, dynamic> stripForStorage(Map<String, dynamic> result) {
  final copy = jsonDecode(jsonEncode(result)) as Map<String, dynamic>;
  final fields = (copy['extracted'] as Map?)?['fields'];
  if (fields is Map) {
    for (final field in fields.values) {
      if (field is Map && field.containsKey('evidence')) field['evidence'] = [];
    }
  }
  return copy;
}

/// 기록을 담는 곳. 실제 앱은 [PreferencesHistoryStorage], 테스트는 [MemoryHistoryStorage].
abstract interface class HistoryStorage {
  Future<String?> read();
  Future<void> write(String json);
  Future<void> delete();
}

/// `shared_preferences`에 JSON 문자열 하나로 저장해요.
class PreferencesHistoryStorage implements HistoryStorage {
  const PreferencesHistoryStorage();

  static const key = 'analysis_history_v1';

  @override
  Future<String?> read() => SharedPreferencesAsync().getString(key);

  @override
  Future<void> write(String json) =>
      SharedPreferencesAsync().setString(key, json);

  @override
  Future<void> delete() => SharedPreferencesAsync().remove(key);
}

/// 메모리에만 두는 저장소 (테스트용).
/// 같은 인스턴스를 새 store에 넘기면 "앱을 다시 켠" 상황을 흉내 낼 수 있어요.
class MemoryHistoryStorage implements HistoryStorage {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String json) async => value = json;

  @override
  Future<void> delete() async => value = null;
}

/// 기기에 남는 분석 기록 (T24). 화면들은 [instance]를 듣고 있다가 바뀌면 다시 그려요.
///
/// 저장소: `shared_preferences`에 JSON 목록 하나. 이미 기기 ID 저장에 쓰고 있고,
/// 기록은 최대 [maxRecords]건이라 데이터베이스(sqflite, hive)까지는 필요 없어요.
class AnalysisHistoryStore extends ChangeNotifier {
  AnalysisHistoryStore({
    this.storage = const PreferencesHistoryStorage(),
    this.now = DateTime.now,
  });

  static final instance = AnalysisHistoryStore();

  /// 오래된 것부터 지워서 이 개수까지만 남겨요.
  static const maxRecords = 100;

  final HistoryStorage storage;
  final DateTime Function() now;

  List<HistoryRecord> _records = const [];
  Future<void>? _loading;
  bool _loaded = false;

  /// 최근 것이 앞
  List<HistoryRecord> get records => _records;
  bool get loaded => _loaded;

  /// 처음 한 번 기기에서 읽어요. 여러 번 불러도 한 번만 읽어요.
  Future<void> load() {
    if (_loaded) return Future.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final text = await storage.read();
      if (text != null) {
        final list = jsonDecode(text) as List<dynamic>;
        _records = List.unmodifiable(
          list
              .whereType<Map>()
              .map((m) => _tryParse(m.cast<String, dynamic>()))
              .whereType<HistoryRecord>(),
        );
      }
    } catch (_) {
      // 저장된 기록을 못 읽어도 앱은 써야 하니 빈 기록으로 시작해요.
      _records = const [];
    }
    _loaded = true;
    notifyListeners();
  }

  HistoryRecord? _tryParse(Map<String, dynamic> json) {
    try {
      return HistoryRecord.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  Future<String> add(AnalysisResult result) async {
    await load();
    final record = HistoryRecord.fromResult(result, now());
    _records = List.unmodifiable([record, ..._records].take(maxRecords));
    notifyListeners();
    await _save();
    return record.id;
  }

  /// 기록의 앱 이름·종류를 바꿔요. 결과 JSON 안의 값도 같이 바꿔서 다시 열어도 같아요.
  Future<void> rename(String id, String name, AppCategory category) async {
    await load();
    _records = List.unmodifiable([
      for (final r in _records)
        if (r.id != id)
          r
        else
          HistoryRecord(
            id: r.id,
            savedAt: r.savedAt,
            appName: name,
            category: category,
            overall: r.overall,
            resultJson: {
              ...r.resultJson,
              'app_name': name,
              'category': category.name,
            },
          ),
    ]);
    notifyListeners();
    await _save();
  }

  Future<void> remove(String id) async {
    await load();
    _records = List.unmodifiable(_records.where((r) => r.id != id));
    notifyListeners();
    await _save();
  }

  /// 지운 기록 되돌리기 (스낵바)
  Future<void> restore(HistoryRecord record) async {
    await load();
    final list = [..._records.where((r) => r.id != record.id), record]
      ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    _records = List.unmodifiable(list.take(maxRecords));
    notifyListeners();
    await _save();
  }

  Future<void> clear() async {
    await load();
    _records = const [];
    notifyListeners();
    try {
      await storage.delete();
    } catch (_) {}
  }

  /// 저장에 실패해도(저장소 오류) 화면의 기록은 그대로 둬요.
  Future<void> _save() async {
    try {
      await storage.write(jsonEncode([for (final r in _records) r.toJson()]));
    } catch (_) {}
  }
}
