import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/api/dify_stream.dart';
import 'package:dongjeon/screens/analysis/evidence_sheet.dart';
import 'package:dongjeon/screens/analysis/result_screen.dart';
import 'package:dongjeon/screens/analysis/summary_tab.dart';
import 'package:dongjeon/theme/app_theme.dart';
import 'package:dongjeon/theme/risk_level.dart';
import 'package:dongjeon/widgets/signal_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AnalysisResult _load(String name) =>
    (DifyEventInterpreter.parseResult(
              File('assets/mock/$name.json').readAsStringSync(),
            )
            as AnalysisCompleted)
        .result;

final _ok = _load('result_ok');
final _unknown = _load('result_unknown');

Future<void> _pump(
  WidgetTester tester,
  AnalysisResult result, {
  Size size = const Size(402, 874),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: ResultScreen(result: result),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openSheet(WidgetTester tester, String field) async {
  final row = find.byKey(ValueKey('signal-$field'));
  await tester.scrollUntilVisible(
    row,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

/// 접어 둔 보통·확인 불가 행을 펼쳐요 (T35).
Future<void> _expandRest(WidgetTester tester) async {
  final toggle = find.byKey(const ValueKey('signal-rest-toggle'));
  await tester.scrollUntilVisible(
    toggle,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  // 작은 화면에서는 아래 고정 안내에 가려질 수 있어 버튼 동작을 바로 불러요.
  // 실제 탭은 '위험·주의만 펼치고' 테스트(기본 크기)에서 확인해요.
  tester.widget<ButtonStyleButton>(toggle).onPressed!();
  await tester.pumpAndSettle();
}

/// 목록을 끝까지 내리면서 보이는 행의 항목 이름을 순서대로 모아요.
Future<List<String>> _rowLabels(WidgetTester tester) async {
  final labels = <String>[];
  for (var i = 0; i < 12; i++) {
    for (final row in tester.widgetList<SignalRow>(find.byType(SignalRow))) {
      if (!labels.contains(row.fieldLabel)) labels.add(row.fieldLabel);
    }
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pumpAndSettle();
  }
  return labels;
}

void main() {
  test('꼭 알아야 할 것: 위험·주의 제목을 먼저, 선택 항목 안내 자리를 남겨요', () {
    // ok 목업: 위험 1 · 주의 2 · 보통 2 · 확인 불가 1, 선택 항목 4개 (2026-12-11 국외 이전 위험→보통)
    expect(highlightLines(_ok), [
      _ok.cards[0].title,
      _ok.cards[1].title,
      '선택 항목 4개는 꺼도 가입할 수 있어요',
    ]);
    // unknown 목업: 조심할 것 없음, 확인 불가 4, 선택 항목 0
    expect(highlightLines(_unknown), [
      SummaryTab.noAttentionLine,
      '약관에서 찾지 못한 항목이 4개 있어요',
    ]);
  });

  testWidgets('요약 탭: 위험·주의만 펼치고 나머지는 접어 둬요', (tester) async {
    await _pump(tester, _ok);
    final attention = [
      for (final c in _ok.cards)
        if (c.level == RiskLevel.danger || c.level == RiskLevel.caution)
          c.fieldLabel,
    ];
    expect(await _rowLabels(tester), attention);
    expect(find.text(SummaryTab.showRestLabel(3)), findsOneWidget);
    // 실제로 눌러서 펼쳐요.
    final toggle = find.byKey(const ValueKey('signal-rest-toggle'));
    await tester.scrollUntilVisible(
      toggle,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text(SummaryTab.hideRestLabel), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(await _rowLabels(tester), [for (final c in _ok.cards) c.fieldLabel]);
  });

  testWidgets('조심할 항목이 없으면 그렇다고 알려주고 나머지는 접어 둬요', (tester) async {
    await _pump(tester, _unknown);
    expect(find.text(SummaryTab.noAttentionLine), findsOneWidget);
    expect(find.text(SummaryTab.noAttentionRow), findsOneWidget);
    expect(find.byType(SignalRow), findsNothing);
    expect(find.text(SummaryTab.showRestLabel(6)), findsOneWidget);
  });

  testWidgets('요약 탭: 종합 카드, 꼭 알아야 할 것, 집계, 안내를 보여줘요', (tester) async {
    await _pump(tester, _ok);
    expect(find.text(ResultScreen.title), findsOneWidget);
    // 뒤로가기는 화면 왼쪽 끝에 있어요.
    expect(tester.getTopLeft(find.byTooltip('뒤로가기')).dx, lessThan(20));
    for (final tab in ResultScreen.tabs) {
      expect(find.text(tab), findsOneWidget);
    }
    expect(find.text('종합 위험도'), findsOneWidget);
    expect(find.text('쇼핑 · 2026.11.27'), findsOneWidget);
    expect(find.text(SummaryTab.highlightTitle), findsOneWidget);
    expect(find.text('3줄 요약'), findsNothing);
    // 위험 카드 제목은 꼭 알아야 할 것과 신호등 행에 한 번씩
    expect(find.text(_ok.cards.first.title), findsNWidgets(2));
    expect(find.text('선택 항목 4개는 꺼도 가입할 수 있어요'), findsOneWidget);
    expect(find.text('6개 항목 중 위험 1 · 주의 2 · 보통 2 · 확인 불가 1'), findsOneWidget);
    expect(find.text(_ok.disclaimer), findsOneWidget);
  });

  testWidgets('0개인 등급도 집계에 보여줘요', (tester) async {
    await _pump(tester, _unknown);
    expect(find.text('6개 항목 중 위험 0 · 주의 0 · 보통 2 · 확인 불가 4'), findsOneWidget);
  });

  testWidgets('위험 시트: 이유·원문·조항·분석일·안내를 보여주고 꺼도 돼요 탭으로 가요', (tester) async {
    await _pump(tester, _ok);
    await _openSheet(tester, 'third_party');
    final card = _ok.cards.first;
    expect(find.text('왜 ‘위험’인가요?'), findsOneWidget);
    expect(find.text('${card.title}. ${card.reason}'), findsOneWidget);
    expect(find.text(card.evidence.first.text), findsOneWidget);
    expect(find.text('개인정보 처리방침 제5조 ②'), findsOneWidget);
    expect(find.text('분석일 2026.11.27'), findsOneWidget);
    expect(find.text(card.note!.replaceAll('. ', '.\n')), findsOneWidget);

    await tester.ensureVisible(find.text(EvidenceSheet.showOptionalLabel));
    await tester.tap(find.text(EvidenceSheet.showOptionalLabel));
    await tester.pumpAndSettle();
    expect(find.byType(EvidenceSheet), findsNothing);
    expect(find.byType(SignalRow), findsNothing);
  });

  testWidgets('시트에 관련 법 조항과 쉬운 설명을 보여줘요 (rules.md 8절)', (tester) async {
    await _pump(tester, _ok);
    await _openSheet(tester, 'third_party');
    expect(find.text(EvidenceSheet.lawLabel), findsOneWidget);
    expect(find.text('개인정보 보호법 제17조'), findsOneWidget);
    expect(find.text('개인정보의 제공'), findsOneWidget);
    expect(find.text(LegalBasis.byField['third_party']!.plain), findsOneWidget);
    expect(find.text(EvidenceSheet.lawCaption), findsOneWidget);
  });

  test('관련 법: 규칙별 조항이 항목 기본값보다 먼저예요', () {
    expect(
      LegalBasis.find(ruleId: 'R-PU-01', field: 'purposes')!.citation,
      '개인정보 보호법 제22조 제1항·제5항',
    );
    expect(
      LegalBasis.find(ruleId: 'R-PU-90', field: 'purposes')!.citation,
      '개인정보 보호법 제15조 제2항',
    );
    // 주민등록번호(제24조의2)와 민감정보(제23조)는 나눠요 (법률 검토 2026-12-11)
    expect(
      LegalBasis.find(ruleId: 'R-CI-01', field: 'collected_items')!.citation,
      '개인정보 보호법 제24조의2',
    );
    expect(
      LegalBasis.find(ruleId: 'R-CI-03', field: 'collected_items')!.citation,
      '개인정보 보호법 제23조',
    );
    // 맞춤형 광고는 개인정보 보호법, 광고 문자·알림(정보통신망법 제50조)은 설명에 함께
    expect(
      LegalBasis.find(ruleId: 'R-AD-02', field: 'ads_marketing')!.law,
      '개인정보 보호법',
    );
    expect(
      LegalBasis.find(ruleId: 'R-AD-02', field: 'ads_marketing')!.plain,
      contains('제50조'),
    );
    expect(LegalBasis.find(ruleId: 'R-XX-99', field: 'unknown'), isNull);
  });

  test('관련 법: 결과의 모든 항목(10개)에 조항이 있어요', () {
    const fields = [
      'collected_items',
      'purposes',
      'retention',
      'third_party',
      'outsourcing',
      'overseas_transfer',
      'ads_marketing',
      'location',
      'children_under_14',
      'withdrawal',
    ];
    for (final f in fields) {
      expect(LegalBasis.byField[f], isNotNull, reason: f);
    }
  });

  testWidgets('보통 시트: 버튼을 누르면 요약 탭에 남아요', (tester) async {
    await _pump(tester, _ok);
    await _expandRest(tester);
    await _openSheet(tester, 'purposes');
    await tester.ensureVisible(find.text(EvidenceSheet.backToResultLabel));
    await tester.tap(find.text(EvidenceSheet.backToResultLabel));
    await tester.pumpAndSettle();
    expect(find.byType(EvidenceSheet), findsNothing);
    expect(find.byType(SignalRow), findsWidgets);
  });

  testWidgets('닫기 버튼은 탭을 바꾸지 않아요', (tester) async {
    await _pump(tester, _ok);
    await _openSheet(tester, 'third_party');
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(find.byType(EvidenceSheet), findsNothing);
    expect(find.byType(SignalRow), findsWidgets);
  });

  testWidgets('조항 번호와 안내가 없으면 줄을 숨기고, 꺼도 되는 항목이 없으면 "확인"이에요', (tester) async {
    // 주의 등급 + 조항·안내·선택 항목이 모두 없는 경우
    const card = SignalCard(
      field: 'retention',
      fieldLabel: '보유 기간',
      level: RiskLevel.caution,
      ruleId: 'R-RE-01',
      title: '제목',
      reason: '이유',
      note: null,
      evidence: [Evidence(text: '원문', article: null)],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EvidenceSheet(
              card: card,
              analyzedAt: DateTime(2026, 1, 2),
              hasOptionalItems: false,
            ),
          ),
        ),
      ),
    );
    expect(find.text('원문'), findsOneWidget);
    expect(find.textContaining(EvidenceSheet.articlePrefix), findsNothing);
    expect(find.text(EvidenceSheet.confirmLabel), findsOneWidget);
    expect(find.text(EvidenceSheet.showOptionalLabel), findsNothing);
  });

  testWidgets('확인 불가 행은 눌러도 시트가 열리지 않아요', (tester) async {
    await _pump(tester, _unknown);
    await _expandRest(tester);
    await _openSheet(tester, 'third_party');
    expect(find.byType(EvidenceSheet), findsNothing);
  });

  testWidgets('뒤로가기 버튼으로 이전 화면에 돌아가요', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ResultScreen(result: _ok),
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('뒤로가기'));
    await tester.pumpAndSettle();
    expect(find.byType(ResultScreen), findsNothing);
  });

  for (final (name, result) in [('ok', _ok), ('unknown', _unknown)]) {
    for (final (size, scale) in [
      (const Size(320, 568), 1.0),
      (const Size(360, 640), 1.5),
      (const Size(1200, 800), 1.0),
    ]) {
      testWidgets('$name 목업: ${size.width.toInt()} 폭, 글자 $scale배에서도 깨지지 않아요', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(tester, result, size: size);
        await _expandRest(tester);
        await tester.drag(find.byType(ListView), const Offset(0, 3000));
        await tester.pumpAndSettle();
        expect(await _rowLabels(tester), hasLength(result.cards.length));
        expect(tester.takeException(), isNull);
        // 확인 불가가 아닌 마지막 행의 시트도 열어 봐요.
        await tester.drag(find.byType(ListView), const Offset(0, 3000));
        await tester.pumpAndSettle();
        final card = result.cards.lastWhere(
          (card) => card.level != RiskLevel.unknown,
        );
        await _openSheet(tester, card.field);
        expect(find.byType(EvidenceSheet), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
