import 'dart:convert';

import 'package:flutter/services.dart';

import '../api/analysis_result.dart';
import '../config.dart';
import '../theme/risk_level.dart';
import 'mock_assets.dart';

/// 미리 분석한 앱 목록과 카테고리 평균 (`docs/api.md` 7절, `data/catalog.json`).
///
/// 배포: `python data/scripts/export_catalog.py --copy-to app/assets/catalog.json`으로
/// 만든 파일을 앱 assets로 넣어 빌드해요.
class Catalog {
  const Catalog({
    required this.updatedAt,
    required this.categoryAverages,
    required this.apps,
  });

  factory Catalog.fromJson(Map<String, dynamic> json) {
    final avg = (json['category_avg'] as Map).cast<String, dynamic>();
    return Catalog(
      updatedAt: DateTime.parse(json['updated_at'] as String),
      categoryAverages: {
        for (final e in avg.entries)
          AppCategory.fromCode(e.key): CategoryAverage.fromJson(
            (e.value as Map).cast<String, dynamic>(),
            updatedAt: DateTime.parse(json['updated_at'] as String),
          ),
      },
      apps: List.unmodifiable(
        (json['apps'] as List).map(
          (a) => CatalogApp.fromJson((a as Map).cast<String, dynamic>()),
        ),
      ),
    );
  }

  static const asset = 'assets/catalog.json';

  final DateTime updatedAt;

  /// 비교 탭(T23)에서 써요. 규칙은 `docs/compare-rules.md`.
  final Map<AppCategory, CategoryAverage> categoryAverages;

  /// `apps.csv` 순서
  final List<CatalogApp> apps;

  static Catalog? _cached;

  /// 앱이 켜져 있는 동안 한 번만 읽어요.
  /// (Future가 아니라 읽은 값을 캐시해요: 다른 zone에서 만든 Future를 기다리면 테스트가 끝나지 않아요)
  static Future<Catalog> load({
    AssetBundle? bundle,
    String path = asset,
  }) async {
    if (bundle != null) return _read(bundle, path);
    return _cached ??= await _read(rootBundle, path);
  }

  static Future<Catalog> _read(AssetBundle bundle, String path) async {
    // loadString은 50KB가 넘으면 다른 isolate에서 읽는데, catalog는 수백 KB라 바이트로 받아 직접 풀어요
    // (위젯 테스트에서도 끝나요).
    final data = await bundle.load(path);
    final text = utf8.decode(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return Catalog.fromJson(jsonDecode(text) as Map<String, dynamic>);
  }
}

class CategoryAverage {
  const CategoryAverage({
    required this.appCount,
    required this.collectedItemCount,
    required this.thirdPartyCount,
    this.updatedAt,
  });

  factory CategoryAverage.fromJson(
    Map<String, dynamic> json, {
    DateTime? updatedAt,
  }) => CategoryAverage(
    updatedAt: updatedAt,
    appCount: json['app_count'] as int,
    collectedItemCount: (json['collected_item_count'] as num?)?.toDouble(),
    thirdPartyCount: (json['third_party_count'] as num?)?.toDouble(),
  );

  /// 평균에 들어간 앱 수. 3개 미만이면 비교하지 않아요.
  final int appCount;

  /// 평균을 낼 앱이 없으면 null
  final double? collectedItemCount;
  final double? thirdPartyCount;

  /// 평균을 낸 날 ("2026.12 기준")
  final DateTime? updatedAt;
}

class CatalogApp {
  const CatalogApp({
    required this.appId,
    required this.appName,
    required this.category,
    required this.overall,
    required this.analyzedAt,
    required this.icon,
    required this.result,
    this.policyUrl,
  });

  factory CatalogApp.fromJson(Map<String, dynamic> json) => CatalogApp(
    appId: json['app_id'] as String,
    appName: json['app_name'] as String,
    category: AppCategory.fromCode(json['category'] as String),
    overall: RiskLevel.fromCode(json['overall'] as String?),
    analyzedAt: DateTime.parse(json['analyzed_at'] as String),
    icon: json['icon'] as String?,
    policyUrl: json['policy_url'] as String?,
    result: AnalysisResult.fromJson(
      (json['result'] as Map).cast<String, dynamic>(),
    ),
  );

  final String appId;
  final String appName;
  final AppCategory category;
  final RiskLevel overall;
  final DateTime analyzedAt;

  /// 아이콘 이미지 주소. null이면 회색 상자.
  final String? icon;

  /// 분석한 처리방침 주소. 같은 링크를 넣으면 이 결과를 다시 써요 (T37).
  final String? policyUrl;

  /// 누르면 이 결과로 결과 화면을 바로 열어요 (기록에는 남기지 않음).
  final AnalysisResult result;
}

/// 비교 탭(T23)이 쓰는 카테고리 평균. 목업 모드에서는 디자인과 값이 같은 목업 catalog를 읽어요.
Future<Map<AppCategory, CategoryAverage>> loadCategoryAverages() async {
  // bundle을 넘기면 캐시를 쓰지 않아서, 목업 catalog가 둘러보기의 캐시와 섞이지 않아요.
  final catalog = AppConfig.useMock
      ? await Catalog.load(bundle: rootBundle, path: MockAssets.catalog)
      : await Catalog.load();
  return catalog.categoryAverages;
}

/// 검색어 비교용: 공백 없이, 영어는 소문자로 ("리그 오브" = "리그오브", "x" = "X")
String searchKey(String s) => s.replaceAll(RegExp(r'\s+'), '').toLowerCase();
