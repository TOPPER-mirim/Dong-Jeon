/// 사전 분석 데이터 `catalog.json` (T14). 형식은 `docs/catalog.schema.json`이에요.
///
/// 지금은 비교 탭이 쓰는 카테고리 평균만 읽어요. 앱 목록(`apps`)은 T25에서 더해요.
library;

import 'dart:convert';

import 'package:flutter/services.dart';

import '../api/analysis_result.dart';
import '../config.dart';
import 'mock_assets.dart';

/// 앱에 넣어 빌드하는 catalog. `data/catalog.json`의 복사본이에요.
/// (두 파일이 달라지면 `flutter test`가 실패해요.)
const catalogAsset = 'assets/catalog.json';

class CategoryAverage {
  const CategoryAverage({
    required this.appCount,
    required this.collectedItemCount,
    required this.thirdPartyCount,
  });

  factory CategoryAverage.fromJson(Map<String, dynamic> json) =>
      CategoryAverage(
        appCount: (json['app_count'] as num).toInt(),
        collectedItemCount: (json['collected_item_count'] as num?)?.toDouble(),
        thirdPartyCount: (json['third_party_count'] as num?)?.toDouble(),
      );

  /// 평균에 들어간 앱 수
  final int appCount;

  /// 평균을 낼 앱이 없으면 null
  final double? collectedItemCount;
  final double? thirdPartyCount;
}

Map<AppCategory, CategoryAverage> parseCategoryAverages(String source) {
  final json = jsonDecode(source) as Map<String, dynamic>;
  final averages = json['category_avg'] as Map<String, dynamic>;
  final byName = AppCategory.values.asNameMap();
  return {
    for (final MapEntry(:key, :value) in averages.entries)
      ?byName[key]: CategoryAverage.fromJson(value as Map<String, dynamic>),
  };
}

/// 목업 모드에서는 디자인과 값이 같은 목업 catalog를 읽어요.
Future<Map<AppCategory, CategoryAverage>> loadCategoryAverages({
  AssetBundle? bundle,
}) async {
  const path = AppConfig.useMock ? MockAssets.catalog : catalogAsset;
  return parseCategoryAverages(await (bundle ?? rootBundle).loadString(path));
}
