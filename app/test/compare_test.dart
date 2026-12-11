import 'dart:convert';
import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/data/catalog.dart';
import 'package:dongjeon/data/compare.dart';
import 'package:dongjeon/screens/analysis/compare_tab.dart';
import 'package:dongjeon/screens/analysis/result_screen.dart';
import 'package:dongjeon/screens/main_shell.dart';
import 'package:dongjeon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// 규칙 테스트는 data/scripts/test_compare.py와 같은 입력·출력이에요.

/// 목업 결과를 읽어요. [edit]로 값을 바꿀 수 있어요.
AnalysisResult _result([void Function(Map<String, dynamic> json)? edit]) {
  final json =
      jsonDecode(File('assets/mock/result_ok.json').readAsStringSync())
          as Map<String, dynamic>;
  edit?.call(json);
  return AnalysisResult.fromJson(json);
}

void Function(Map<String, dynamic>) _metrics(int items, int parties) =>
    (json) => json['metrics'] = {
      'collected_item_count': items,
      'third_party_count': parties,
    };

void _notFound(Map<String, dynamic> json, String field) {
  final extracted = json['extracted'] as Map<String, dynamic>;
  final fields = extracted['fields'] as Map<String, dynamic>;
  (fields[field] as Map<String, dynamic>)['found'] = false;
}

Map<AppCategory, CategoryAverage> _shopping({int appCount = 6}) => {
  AppCategory.shopping: CategoryAverage(
    appCount: appCount,
    collectedItemCount: 9,
    thirdPartyCount: 1.2,
    updatedAt: DateTime(2026, 11, 5),
  ),
};

Catalog _readCatalog(String path) => Catalog.fromJson(
  jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>,
);

final _mockAverages = _readCatalog('assets/mock/catalog.json').categoryAverages;

Future<void> _pump(
  WidgetTester tester,
  AnalysisResult result, {
  Size size = const Size(402, 874),
  Future<Map<AppCategory, CategoryAverage>> Function()? load,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: buildAppTheme(),
      home: ResultScreen(
        result: result,
        loadAverages: load ?? () async => _mockAverages,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(ResultScreen.tabs[2]));
  await tester.pumpAndSettle();
}

void main() {
  group('비교 규칙', () {
    test('디자인 예시: 배지, 값, 막대, 한 줄 요약', () {
      final comparison = compareWithAverage(_result(), _shopping());
      final [items, parties] = comparison.cards;
      // 18 ÷ 9 = 2지만 배수로 말하지 않아요 (docs/compare-rules.md 4절)
      expect(items.badge!.text, '평균보다 많아요');
      expect((items.valueText, items.averageText), ('18개', '9개'));
      expect((items.valueRatio, items.averageRatio), (1, 0.5));
      expect(parties.badge!.text, '평균보다 많아요');
      expect((parties.valueText, parties.averageText), ('3곳', '1.2곳'));
      expect(comparison.headline, '이 앱은 쇼핑 앱 평균보다 정보를 주는 회사가 많아요.');
    });

    test('둘 다 "많아요"면 평균에서 더 먼 지표를 골라요', () {
      expect(
        compareWithAverage(_result(_metrics(12, 5)), _shopping()).headline,
        '이 앱은 쇼핑 앱 평균보다 정보를 주는 회사가 많아요.',
      );
    });

    test('배지 경계값', () {
      for (final (value, average, text) in <(int, double, String)>[
        (18, 9, '평균보다 많아요'),
        (30, 10, '평균보다 많아요'),
        (25, 10, '평균보다 많아요'),
        (12, 10, '평균보다 많아요'),
        (119, 100, '평균과 비슷해요'),
        (10, 10, '평균과 비슷해요'),
        (81, 100, '평균과 비슷해요'),
        (8, 10, '평균보다 적어요'),
        (0, 1.2, '평균보다 적어요'),
        (0, 0, '평균과 비슷해요'),
        (2, 0, '평균보다 많아요'),
      ]) {
        expect(
          compareBadge(value, average).text,
          text,
          reason: '$value vs $average',
        );
      }
    });

    test('평균 표시', () {
      for (final (value, text) in <(double, String)>[
        (9, '9'),
        (1.2, '1.2'),
        (1.25, '1.3'),
        (9.04, '9'),
        (0, '0'),
      ]) {
        expect(formatAverage(value), text, reason: '$value');
      }
    });

    test('앱이 3개 미만, 기타 카테고리, 평균 없음은 비교하지 않아요', () {
      for (final comparison in [
        compareWithAverage(_result(), _shopping(appCount: 2)),
        compareWithAverage(
          _result((json) => json['category'] = 'etc'),
          _shopping(),
        ),
        compareWithAverage(_result(), const {}),
      ]) {
        expect(comparison.comparable, isFalse);
        expect(comparison.cards, isEmpty);
      }
    });

    test('못 찾은 지표는 0이어도 "적어요"로 보이지 않아요', () {
      final comparison = compareWithAverage(
        _result((json) {
          _metrics(18, 0)(json);
          _notFound(json, 'third_party');
        }),
        _shopping(),
      );
      final parties = comparison.cards[1];
      expect(parties.valueText, metricNotFoundText);
      expect(parties.badge, isNull);
      expect(parties.valueRatio, isNull);
      expect(comparison.headline, '이 앱은 쇼핑 앱 평균보다 수집하는 항목이 많아요.');
    });

    test('두 지표 모두 못 찾으면 비교하지 않아요', () {
      final comparison = compareWithAverage(
        _result((json) {
          _notFound(json, 'third_party');
          _notFound(json, 'collected_items');
        }),
        _shopping(),
      );
      expect(comparison.comparable, isFalse);
      expect(comparison.cards, hasLength(2));
    });

    test('직접 고른 종류가 있으면 그 평균과 견줘요', () {
      final etc = _result((json) => json['category'] = 'etc');
      expect(compareWithAverage(etc, _shopping()).comparable, isFalse);
      expect(
        compareWithAverage(
          etc,
          _shopping(),
          category: AppCategory.shopping,
        ).headline,
        '이 앱은 쇼핑 앱 평균보다 정보를 주는 회사가 많아요.',
      );
    });

    test('비슷하거나 적을 때의 요약', () {
      expect(
        compareWithAverage(_result(_metrics(9, 1)), _shopping()).headline,
        '이 앱은 쇼핑 앱 평균과 비슷해요.',
      );
      expect(
        compareWithAverage(_result(_metrics(4, 1)), _shopping()).headline,
        '이 앱은 쇼핑 앱 평균보다 수집하는 항목이 적어요.',
      );
    });
  });

  group('catalog', () {
    test('앱에 넣은 catalog의 카테고리 평균을 읽어요', () {
      expect(
        _readCatalog(Catalog.asset).categoryAverages.keys,
        containsAll([
          AppCategory.sns,
          AppCategory.shopping,
          AppCategory.game,
          AppCategory.study,
        ]),
      );
    });
  });

  group('비교 탭', () {
    testWidgets('앱 수·기준 달, 한 줄 요약, 지표 카드를 보여줘요', (tester) async {
      await _pump(tester, _result(), load: () async => _shopping());
      for (final text in [
        '쇼핑 앱 6개와 비교했어요',
        '미리 분석한 앱의 평균 · 2026.11 기준',
        '이 앱은 쇼핑 앱 평균보다 정보를 주는 회사가 많아요.',
        CompareTab.exploreLabel(AppCategory.shopping),
        '수집 항목 수',
        '제 3자 제공 업체 수',
        '18개',
        '9개',
        '3곳',
        '1.2곳',
        _result().disclaimer,
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.text('평균보다 많아요'), findsNWidgets(2));
      expect(find.textContaining('배 많아요'), findsNothing);
    });

    testWidgets('비교해 보기를 누르면 카테고리를 넘겨 둘러보기를 열어 달라고 해요', (tester) async {
      addTearDown(() => exploreRequests.value = null);
      await _pump(tester, _result());
      await tester.tap(
        find.text(CompareTab.exploreLabel(AppCategory.shopping)),
      );
      await tester.pumpAndSettle();
      expect(exploreRequests.value?.category, AppCategory.shopping);
    });

    testWidgets('기타 앱은 비교할 앱이 없다고 알리고, 종류를 고르면 비교해요', (tester) async {
      await _pump(
        tester,
        _result((json) => json['category'] = 'etc'),
        size: const Size(402, 1100),
      );
      expect(find.text("아직 비교할 '기타' 앱이 없어요"), findsOneWidget);
      expect(find.textContaining('비교해 보기'), findsNothing);

      await tester.tap(find.text(CompareTab.pickOtherLabel));
      await tester.pumpAndSettle();
      expect(find.text(CompareTab.pickTitle), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pick-shopping')));
      await tester.pumpAndSettle();
      expect(find.textContaining('쇼핑 앱'), findsWidgets);
      expect(find.byKey(const ValueKey('metric-third_party')), findsOneWidget);

      // 다른 탭에 다녀와도 고른 종류가 남아요.
      await tester.tap(find.text(ResultScreen.tabs[0]));
      await tester.pumpAndSettle();
      await tester.tap(find.text(ResultScreen.tabs[2]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('metric-third_party')), findsOneWidget);
    });

    testWidgets('"둘러보기 열기"는 종류를 정하지 않고 열어요', (tester) async {
      addTearDown(() => exploreRequests.value = null);
      await _pump(tester, _result((json) => json['category'] = 'etc'));
      await tester.ensureVisible(find.text(CompareTab.openExploreLabel));
      await tester.tap(find.text(CompareTab.openExploreLabel));
      await tester.pumpAndSettle();
      expect(exploreRequests.value, isNotNull);
      expect(exploreRequests.value!.category, isNull);
    });

    testWidgets('평균을 못 읽으면 알려줘요', (tester) async {
      await _pump(
        tester,
        _result(),
        load: () async => throw const FormatException('깨진 파일'),
      );
      expect(find.text(CompareTab.loadErrorTitle), findsOneWidget);
    });

    testWidgets('못 찾은 지표 카드는 글로 알려줘요', (tester) async {
      await _pump(
        tester,
        _result((json) => _notFound(json, 'third_party')),
        size: const Size(402, 1100),
      );
      expect(find.text(CompareTab.notCompared), findsOneWidget);
      expect(
        find.text(CompareTab.missingText(CompareMetric.thirdParty)),
        findsOneWidget,
      );
      await tester.tap(
        find.text(CompareTab.summaryLabel(CompareMetric.thirdParty)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CompareTab), findsNothing);
    });

    for (final (size, scale) in [
      (const Size(320, 568), 1.0),
      (const Size(360, 640), 1.5),
      (const Size(1200, 800), 1.0),
    ]) {
      testWidgets('${size.width.toInt()} 폭, 글자 $scale배에서도 깨지지 않아요', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final result in [
          _result(),
          _result((json) => _notFound(json, 'third_party')),
          _result((json) => json['category'] = 'etc'),
        ]) {
          await _pump(tester, result, size: size);
          await tester.drag(find.byType(ListView), const Offset(0, -2000));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }
  });
}
