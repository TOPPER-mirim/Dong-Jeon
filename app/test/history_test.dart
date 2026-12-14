import 'dart:convert';
import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/api/dify_stream.dart';
import 'package:dongjeon/data/analysis_history.dart';
import 'package:dongjeon/data/history_filter.dart';
import 'package:dongjeon/screens/analysis/result_screen.dart';
import 'package:dongjeon/screens/history/history_filter_sheet.dart';
import 'package:dongjeon/screens/history_screen.dart';
import 'package:dongjeon/screens/home/inspect_card.dart';
import 'package:dongjeon/screens/home/inspect_request.dart';
import 'package:dongjeon/theme/app_theme.dart';
import 'package:dongjeon/theme/risk_level.dart';
import 'package:dongjeon/widgets/category_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AnalysisResult _load(String name) =>
    (DifyEventInterpreter.parseResult(
              File('assets/mock/$name.json').readAsStringSync(),
            )
            as AnalysisCompleted)
        .result;

/// 원본 결과를 이름·카테고리·등급만 바꿔서 여러 개 만들어요.
AnalysisResult _variant(String appName, String category, String overall) {
  final json = Map<String, dynamic>.of(_load('result_ok').json)
    ..['app_name'] = appName
    ..['category'] = category
    ..['overall'] = overall;
  return AnalysisResult.fromJson(json);
}

/// 2026-11-25 (수) 오후 3시
final _now = DateTime(2026, 11, 25, 15);

HistoryRecord _record(
  String id,
  DateTime at, {
  RiskLevel level = RiskLevel.caution,
  AppCategory category = AppCategory.shopping,
}) => HistoryRecord(
  id: id,
  savedAt: at,
  appName: id,
  category: category,
  overall: level,
  resultJson: const {},
);

Future<AnalysisHistoryStore> _storeWith(
  List<(AnalysisResult, DateTime)> items, [
  MemoryHistoryStorage? storage,
]) async {
  var clock = _now;
  final store = AnalysisHistoryStore(
    storage: storage ?? MemoryHistoryStorage(),
    now: () => clock,
  );
  for (final (result, at) in items) {
    clock = at;
    await store.add(result);
  }
  return store;
}

Future<void> _pump(WidgetTester tester, AnalysisHistoryStore store) async {
  tester.view.physicalSize = const Size(402, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: HistoryScreen(store: store, now: () => _now),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('묶음·문구', () {
    test('오늘 / 이번 주(월요일부터) / 이전으로 나뉘어요', () {
      expect(
        HistoryGroup.of(DateTime(2026, 11, 25, 0, 1), _now),
        HistoryGroup.today,
      );
      expect(
        HistoryGroup.of(DateTime(2026, 11, 23, 9), _now),
        HistoryGroup.thisWeek,
      );
      expect(
        HistoryGroup.of(DateTime(2026, 11, 22, 23), _now),
        HistoryGroup.earlier,
      );
    });

    test('행 둘째 줄: 오늘은 시각, 그 전은 날짜', () {
      expect(
        historyCaption(_record('a', DateTime(2026, 11, 25, 20, 34)), _now),
        '쇼핑 · 오후 8:34',
      );
      expect(
        historyCaption(_record('a', DateTime(2026, 11, 25, 0, 5)), _now),
        '쇼핑 · 오전 12:05',
      );
      expect(
        historyCaption(_record('a', DateTime(2026, 11, 18, 9)), _now),
        '쇼핑 · 2026.11.18',
      );
    });

    test('필터 조합: 등급 × 기간 × 카테고리', () {
      final records = [
        _record('today-caution-shop', DateTime(2026, 11, 25, 9)),
        _record(
          'oct-danger-sns',
          DateTime(2026, 10, 2),
          level: RiskLevel.danger,
          category: AppCategory.sns,
        ),
        _record(
          'aug-normal-game',
          DateTime(2026, 8, 20),
          level: RiskLevel.normal,
          category: AppCategory.game,
        ),
        _record(
          'lastyear-danger-shop',
          DateTime(2025, 11, 1),
          level: RiskLevel.danger,
        ),
      ];
      List<String> ids(HistoryFilter f) => [
        for (final r in f.apply(records, _now)) r.id,
      ];
      expect(ids(const HistoryFilter(period: HistoryPeriod.thisMonth)), [
        'today-caution-shop',
      ]);
      expect(ids(const HistoryFilter(period: HistoryPeriod.threeMonths)), [
        'today-caution-shop',
        'oct-danger-sns',
      ]);
      expect(ids(const HistoryFilter(period: HistoryPeriod.oneYear)).length, 3);
      expect(ids(const HistoryFilter(level: RiskLevel.danger)), [
        'oct-danger-sns',
        'lastyear-danger-shop',
      ]);
      expect(
        ids(
          const HistoryFilter(
            level: RiskLevel.danger,
            period: HistoryPeriod.oneYear,
            category: AppCategory.sns,
          ),
        ),
        ['oct-danger-sns'],
      );
      expect(const HistoryFilter(level: RiskLevel.danger).isDetailed, isFalse);
      expect(const HistoryFilter(category: AppCategory.sns).isDetailed, isTrue);
    });
  });

  group('저장', () {
    test('앱을 다시 켜도(새 store) 기록이 남고, 최근 것이 앞에 와요', () async {
      final storage = MemoryHistoryStorage();
      await _storeWith([
        (_variant('첫째', 'shopping', 'normal'), DateTime(2026, 11, 20, 10)),
        (_variant('둘째', 'sns', 'caution'), DateTime(2026, 11, 24, 10)),
        (_variant('셋째', 'game', 'danger'), DateTime(2026, 11, 25, 10)),
      ], storage);
      final reopened = AnalysisHistoryStore(storage: storage);
      await reopened.load();
      expect([for (final r in reopened.records) r.appName], ['셋째', '둘째', '첫째']);
      final r = reopened.records.first;
      expect((r.category, r.overall), (AppCategory.game, RiskLevel.danger));
      expect(r.toResult()?.displayName, '셋째');
    });

    test('저장 데이터에 이미지·URL·붙여 넣은 원문이 없고, 추출 단계 근거 문장은 빼요', () async {
      final storage = MemoryHistoryStorage();
      await _storeWith([(_load('result_ok'), _now)], storage);
      final saved = storage.value!;
      final record = (jsonDecode(saved) as List).single as Map<String, dynamic>;
      expect(record.keys.toSet(), {
        'id',
        'saved_at',
        'app_name',
        'category',
        'overall',
        'result',
      });
      final fields = (record['result']['extracted']['fields'] as Map).values;
      expect(fields.every((f) => (f['evidence'] as List).isEmpty), isTrue);
      expect(saved.contains('http'), isFalse);
      expect(saved.contains('base64'), isFalse);
      // 결과 화면의 근거 시트는 카드 근거를 쓰므로 남아 있어요.
      expect((record['result']['cards'] as List).first['evidence'], isNotEmpty);
    });

    test('${AnalysisHistoryStore.maxRecords}건을 넘으면 오래된 것부터 지워요', () async {
      final store = await _storeWith([
        for (var i = 0; i < AnalysisHistoryStore.maxRecords + 3; i++)
          (
            _variant('앱$i', 'shopping', 'normal'),
            _now.add(Duration(minutes: i)),
          ),
      ]);
      expect(store.records.length, AnalysisHistoryStore.maxRecords);
      expect(store.records.last.appName, '앱3');
    });

    test('저장된 내용이 깨져 있어도 빈 기록으로 시작해요', () async {
      final storage = MemoryHistoryStorage()..value = '{깨짐';
      final store = AnalysisHistoryStore(storage: storage);
      await store.load();
      expect(store.loaded, isTrue);
      expect(store.records, isEmpty);
    });
  });

  group('화면', () {
    testWidgets('기록이 없으면 빈 화면 안내', (tester) async {
      await _pump(
        tester,
        AnalysisHistoryStore(storage: MemoryHistoryStorage()),
      );
      expect(find.text(HistoryScreen.emptyTitle), findsOneWidget);
    });

    testWidgets('오늘·이번 주·이전으로 묶어 보여주고, 칩으로 등급을 걸러요', (tester) async {
      final store = await _storeWith([
        (_variant('지난달앱', 'shopping', 'danger'), DateTime(2026, 10, 30, 9)),
        (_variant('월요일앱', 'sns', 'normal'), DateTime(2026, 11, 23, 9)),
        (
          _variant('오늘앱', 'shopping', 'caution'),
          DateTime(2026, 11, 25, 12, 12),
        ),
      ]);
      await _pump(tester, store);
      for (final t in [
        '오늘',
        '이번 주',
        '이전',
        '오늘앱',
        '월요일앱',
        '지난달앱',
        '쇼핑 · 오후 12:12',
        'SNS · 2026.11.23',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      await tester.tap(find.byKey(const ValueKey('history-chip-danger')));
      await tester.pumpAndSettle();
      expect(find.text('지난달앱'), findsOneWidget);
      expect(find.text('오늘앱'), findsNothing);
      expect(find.text('오늘'), findsNothing);
    });

    testWidgets('행마다 카테고리 아이콘을 보여줘요 (T39)', (tester) async {
      final store = await _storeWith([
        (_variant('쇼핑앱', 'shopping', 'caution'), DateTime(2026, 11, 25, 9)),
        (_variant('게임앱', 'game', 'normal'), DateTime(2026, 11, 25, 10)),
      ]);
      await _pump(tester, store);
      expect(
        tester
            .widgetList<CategoryAppIcon>(find.byType(CategoryAppIcon))
            .map((i) => i.category),
        unorderedEquals([AppCategory.shopping, AppCategory.game]),
      );
    });

    testWidgets('필터 시트: 카테고리를 고르고 적용하면 "적용 중" 줄과 "총 N건" 목록 (T49)', (
      tester,
    ) async {
      final store = await _storeWith([
        (_variant('쇼핑1', 'shopping', 'caution'), DateTime(2026, 11, 25, 9)),
        (_variant('쇼핑2', 'shopping', 'normal'), DateTime(2026, 11, 2, 9)),
        (_variant('게임1', 'game', 'normal'), DateTime(2026, 11, 24, 9)),
      ]);
      await _pump(tester, store);
      await tester.tap(find.bySemanticsLabel('필터'));
      await tester.pumpAndSettle();
      expect(find.byType(HistoryFilterSheet), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sheet-category-쇼핑')));
      await tester.tap(find.byKey(const ValueKey('sheet-period-이번달')));
      await tester.pump();
      // 버튼에 맞는 기록 수가 바로 보여요.
      expect(find.text(HistoryFilterSheet.applyLabel(2)), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sheet-level-위험')));
      await tester.pump();
      expect(find.text(HistoryFilterSheet.applyLabel(0)), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sheet-level-전체')));
      await tester.pump();
      await tester.tap(find.text(HistoryFilterSheet.applyLabel(2)));
      await tester.pumpAndSettle();
      expect(find.text('총 2건'), findsOneWidget);
      expect(find.text('이번달 · 쇼핑'), findsOneWidget);
      expect(find.text('게임1'), findsNothing);
      expect(find.text('오늘'), findsNothing);

      // 등급 칩은 등급만 바꾸고 기간·카테고리는 그대로예요.
      await tester.tap(find.byKey(const ValueKey('history-chip-caution')));
      await tester.pumpAndSettle();
      expect(find.text('주의 · 이번달 · 쇼핑'), findsOneWidget);
      expect(find.text('총 1건'), findsOneWidget);

      // "초기화"를 누르면 다시 묶음 목록
      await tester.tap(find.byKey(const ValueKey('history-filter-reset')));
      await tester.pumpAndSettle();
      expect(find.text('게임1'), findsOneWidget);
      expect(find.textContaining('총 '), findsNothing);
    });

    testWidgets('조건에 맞는 기록이 없으면 "필터 초기화" (T49)', (tester) async {
      final store = await _storeWith([
        (_variant('쇼핑1', 'shopping', 'normal'), DateTime(2026, 11, 25, 9)),
      ]);
      await _pump(tester, store);
      await tester.tap(find.byKey(const ValueKey('history-chip-danger')));
      await tester.pumpAndSettle();
      expect(find.text(HistoryScreen.noMatchTitle), findsOneWidget);
      await tester.tap(find.text(HistoryScreen.resetFilter));
      await tester.pumpAndSettle();
      expect(find.text('쇼핑1'), findsOneWidget);
    });

    testWidgets('필터 시트의 "초기화"는 시트 안 선택을 처음으로 돌려요 (T49)', (tester) async {
      final store = await _storeWith([
        (_variant('쇼핑1', 'shopping', 'normal'), DateTime(2026, 11, 25, 9)),
        (_variant('게임1', 'game', 'normal'), DateTime(2026, 11, 24, 9)),
      ]);
      await _pump(tester, store);
      await tester.tap(find.bySemanticsLabel('필터'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sheet-category-게임')));
      await tester.pump();
      expect(find.text(HistoryFilterSheet.applyLabel(1)), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sheet-reset')));
      await tester.pump();
      expect(find.text(HistoryFilterSheet.applyLabel(2)), findsOneWidget);
    });

    testWidgets('행을 누르면 저장된 결과로 결과 화면을 열어요', (tester) async {
      final store = await _storeWith([(_load('result_ok'), _now)]);
      await _pump(tester, store);
      await tester.tap(find.text('OO마켓'));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      // 꼭 알아야 할 것(T35)과 신호등 행에 위험 카드 제목이 보여요
      expect(find.text('연락처·위치 정보가 광고 업체 3곳에 제공돼요'), findsNWidgets(2));
    });

    testWidgets('이름 없는 기록은 "이름 넣기"로 결과를 열고, 이름을 넣으면 기록이 바뀌어요 (T45)', (
      tester,
    ) async {
      final storage = MemoryHistoryStorage();
      final unnamed = AnalysisResult.fromJson({
        ..._load('result_ok').json,
        'app_name': null,
        'category': 'etc',
      });
      final store = await _storeWith([(unnamed, _now)], storage);
      await _pump(tester, store);
      expect(find.text(AnalysisResult.unnamedApp), findsOneWidget);
      expect(find.textContaining('카테고리 없음'), findsOneWidget);

      await tester.tap(find.text('이름 넣기'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('app-name')), '토끼톡');
      await tester.tap(find.text('게임'));
      await tester.pump();
      await tester.ensureVisible(find.text('저장'));
      await tester.tap(find.text('저장'));
      await tester.pumpAndSettle();

      final record = store.records.single;
      expect(record.appName, '토끼톡');
      expect(record.category, AppCategory.game);
      expect(record.toResult()?.appName, '토끼톡');
      // 앱을 다시 켜도 남아 있어요.
      final reopened = AnalysisHistoryStore(storage: storage);
      await reopened.load();
      expect(reopened.records.single.displayName, '토끼톡');

      await tester.tap(find.byTooltip('뒤로가기'));
      await tester.pumpAndSettle();
      expect(find.text('토끼톡'), findsOneWidget);
      expect(find.text('이름 넣기'), findsNothing);
    });

    testWidgets('왼쪽으로 밀면 "삭제" 버튼이 나오고, 누르면 지우고, 되돌리기로 살려요 (T49)', (
      tester,
    ) async {
      final store = await _storeWith([(_load('result_ok'), _now)]);
      await _pump(tester, store);
      final id = store.records.single.id;
      await tester.drag(find.text('OO마켓'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      // 밀기만 해서는 지우지 않아요.
      expect(store.records.length, 1);
      // 열린 상태에서 행을 누르면 닫혀요 (결과 화면을 열지 않음).
      await tester.tap(find.text('OO마켓'));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsNothing);
      await tester.drag(find.text('OO마켓'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('history-delete-$id')));
      await tester.pumpAndSettle();
      expect(store.records, isEmpty);
      expect(find.text(HistoryScreen.deleted), findsOneWidget);
      await tester.tap(find.text(HistoryScreen.undo));
      await tester.pumpAndSettle();
      expect(store.records.length, 1);
    });

    testWidgets('기록이 없으면 "약관 검사하러 가기"로 홈 입력을 열어요 (T49)', (tester) async {
      final store = await _storeWith([]);
      await _pump(tester, store);
      inspectRequests.value = null;
      await tester.tap(find.text(HistoryScreen.emptyAction));
      await tester.pump();
      expect(inspectRequests.value?.tab, InspectTab.file);
      inspectRequests.value = null;
    });
  });
}
