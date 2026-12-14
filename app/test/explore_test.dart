import 'dart:convert';
import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/data/analysis_history.dart';
import 'package:dongjeon/data/catalog.dart';
import 'package:dongjeon/screens/analysis/result_screen.dart';
import 'package:dongjeon/screens/explore_screen.dart';
import 'package:dongjeon/screens/home/inspect_card.dart';
import 'package:dongjeon/screens/home/inspect_request.dart';
import 'package:dongjeon/screens/main_shell.dart';
import 'package:dongjeon/theme/app_theme.dart';
import 'package:dongjeon/widgets/app_gnb.dart';
import 'package:dongjeon/widgets/category_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Catalog _read(String path) => Catalog.fromJson(
  jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>,
);

/// 목업 catalog (`docs/mock/catalog.json` 복사본): OO마켓(쇼핑), △△스터디(학습)
final _mock = _read('assets/mock/catalog.json');

Future<void> _pump(
  WidgetTester tester, {
  Catalog? catalog,
  AppCategory? category,
}) async {
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: buildAppTheme(),
      home: Scaffold(
        body: ExploreScreen(
          loadCatalog: () async => catalog ?? _mock,
          initialCategory: category,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('앱에 들어가는 catalog(assets/catalog.json)를 읽을 수 있고 카테고리마다 5개 이상', () {
    final c = _read('assets/catalog.json');
    expect(c.apps.length, greaterThanOrEqualTo(30));
    for (final cat in [
      AppCategory.sns,
      AppCategory.shopping,
      AppCategory.game,
      AppCategory.study,
    ]) {
      expect(
        c.apps.where((a) => a.category == cat).length,
        greaterThanOrEqualTo(5),
        reason: cat.name,
      );
      expect(c.categoryAverages[cat]?.appCount, greaterThanOrEqualTo(5));
    }
    // 결과의 앱 이름·카테고리는 목록 행과 같아요 (export_catalog.py가 맞춤)
    expect(
      c.apps.every(
        (a) => a.result.appName == a.appName && a.result.category == a.category,
      ),
      isTrue,
    );
  });

  test('assets/catalog.json이 레포 data/catalog.json과 같아요 (다시 만들었으면 복사하기)', () {
    final repo = File('../data/catalog.json');
    if (!repo.existsSync()) return; // 앱 폴더만 받은 경우
    expect(
      File('assets/catalog.json').readAsStringSync(),
      repo.readAsStringSync(),
      reason:
          'python data/scripts/export_catalog.py --copy-to app/assets/catalog.json',
    );
  });

  test('검색어 비교는 공백·대소문자를 무시해요', () {
    expect(searchKey('리그 오브 레전드').contains(searchKey('리그오브')), isTrue);
    expect(searchKey('X(트위터)').contains(searchKey('x')), isTrue);
  });

  testWidgets('목록 행: 이름, 등급, "카테고리 · 날짜 기준"', (tester) async {
    await _pump(tester);
    expect(find.text('OO마켓'), findsOneWidget);
    expect(find.text('쇼핑 · 2026.11.27 기준'), findsOneWidget);
    expect(find.text('△△스터디'), findsOneWidget);
  });

  testWidgets('아이콘 주소가 없으면 카테고리 아이콘을 보여줘요 (T39)', (tester) async {
    expect(_mock.apps.every((a) => a.icon == null), isTrue);
    await _pump(tester);
    final icons = tester
        .widgetList<CategoryAppIcon>(find.byType(CategoryAppIcon))
        .map((i) => i.category);
    expect(icons, containsAll([AppCategory.shopping, AppCategory.study]));
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('검색하면 바로 걸러지고, 없으면 안내가 나와요', (tester) async {
    await _pump(tester);
    await tester.enterText(find.byType(TextField), '스터디');
    await tester.pumpAndSettle();
    expect(find.text('△△스터디'), findsOneWidget);
    expect(find.text('OO마켓'), findsNothing);
    await tester.enterText(find.byType(TextField), '없는앱');
    await tester.pumpAndSettle();
    expect(find.text(ExploreScreen.noResultTitle('없는앱')), findsOneWidget);
    // "이 앱 직접 분석하기"는 홈의 입력 카드를 열어 달라고 해요.
    inspectRequests.value = null;
    await tester.tap(find.text(ExploreScreen.inspectLabel));
    await tester.pump();
    expect(inspectRequests.value?.tab, InspectTab.file);
    inspectRequests.value = null;
  });

  testWidgets('카테고리 칩으로 걸러요, 처음 카테고리를 정해 들어올 수도 있어요', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('explore-chip-study')));
    await tester.pumpAndSettle();
    expect(find.text('OO마켓'), findsNothing);
    expect(find.text('△△스터디'), findsOneWidget);
    await _pump(tester, category: AppCategory.shopping);
    expect(find.text('OO마켓'), findsOneWidget);
    expect(find.text('△△스터디'), findsNothing);
  });

  testWidgets('누르면 저장된 결과로 결과 화면을 열고, 기록에는 남기지 않아요', (tester) async {
    final before = AnalysisHistoryStore.instance.records.length;
    await _pump(tester);
    await tester.tap(find.text('OO마켓'));
    await tester.pumpAndSettle();
    expect(find.byType(ResultScreen), findsOneWidget);
    expect(AnalysisHistoryStore.instance.records.length, before);
  });

  testWidgets('openExplore: 결과 화면을 닫고 둘러보기 탭을 그 카테고리로 열어요 (비교 탭 T23용)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => exploreRequests.value = null);
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const MainShell()),
    );
    await tester.pumpAndSettle();
    final ctx = tester.element(find.byType(MainShell));
    Navigator.of(ctx).push(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(result: _mock.apps.first.result),
      ),
    );
    await tester.pumpAndSettle();
    openExplore(
      tester.element(find.byType(ResultScreen)),
      category: AppCategory.study,
    );
    await tester.pumpAndSettle();
    expect(find.byType(ResultScreen), findsNothing);
    final gnb = tester.widget<AppGnb>(find.byType(AppGnb));
    expect(gnb.current, AppTab.explore);
    final chip = find.byKey(const ValueKey('explore-chip-study'));
    expect(chip, findsOneWidget);
  });
}
