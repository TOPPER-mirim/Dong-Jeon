import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/api/dify_stream.dart';
import 'package:dongjeon/screens/analysis/evidence_sheet.dart';
import 'package:dongjeon/screens/analysis/app_name_form.dart';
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
  String? notice,
  Future<void> Function(String, AppCategory)? onRename,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: ResultScreen(result: result, notice: notice, onRename: onRename),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openSheet(
  WidgetTester tester,
  String field, {
  AnalysisResult? result,
}) async {
  // 위 "꼭 알아야 할 것" 상자에 있으면 거기서, 아니면 접힌 신호등을 펼쳐서 눌러요.
  final mustKnow = mustKnowCards(result ?? _ok).any((c) => c.field == field);
  final row = find.byKey(
    ValueKey(mustKnow ? 'must-know-$field' : 'signal-$field'),
  );
  final scrollable = find.byType(Scrollable).first;
  if (mustKnow) {
    await tester.drag(find.byType(ListView), const Offset(0, 3000));
    await tester.pumpAndSettle();
  } else {
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('signal-rest-toggle')),
      200,
      scrollable: scrollable,
    );
    if (find.text(SummaryTab.hideRestLabel).evaluate().isEmpty) {
      await _expandRest(tester);
    }
  }
  await tester.scrollUntilVisible(row, 200, scrollable: scrollable);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

/// 접어 둔 신호등 행을 펼쳐요 (T35, T41).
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
  test('3줄 요약: 위험·주의 제목을 먼저, 선택 항목 안내 자리를 남겨요', () {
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

  test('꼭 알아야 할 것: 위험만, 위험이 없으면 주의를 올려요', () {
    expect(mustKnowCards(_ok).map((c) => c.level), [RiskLevel.danger]);
    final cautionOnly = [
      for (final c in _ok.cards)
        if (c.level != RiskLevel.danger) c,
    ];
    expect(cautionOnly.where((c) => c.level == RiskLevel.caution).length, 2);
    expect(mustKnowCards(_unknown), isEmpty);
  });

  test('꼭 알아야 할 것 둘째 줄은 시트 안내를 짧게 줄여요', () {
    expect(
      shortNote('이 항목은 선택 동의예요. 체크하지 않아도 가입할 수 있어요.'),
      '선택 동의라 꺼도 가입할 수 있어요',
    );
    expect(
      shortNote('이 항목은 필수 동의라 끌 수 없어요. 가입 전에 한 번 더 생각해 보세요.'),
      '필수 항목이라 끌 수 없어요',
    );
    expect(
      shortNote('이 항목은 끌 수 없어요. 법에서 정한 보관이라 선택 항목이 아니에요.'),
      '법에서 정한 보관이라 끌 수 없어요',
    );
    expect(shortNote(null), isNull);
  });

  testWidgets('요약 탭: 꼭 알아야 할 것만 보이고 신호등은 모두 접어 둬요', (tester) async {
    await _pump(tester, _ok);
    expect(find.byKey(const ValueKey('must-know-third_party')), findsOneWidget);
    expect(find.byType(SignalRow), findsNothing);
    // 실제로 눌러서 펼쳐요.
    final toggle = find.byKey(const ValueKey('signal-rest-toggle'));
    await tester.scrollUntilVisible(
      toggle,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(SummaryTab.showRestLabel(5)), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text(SummaryTab.hideRestLabel), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, 3000));
    await tester.pumpAndSettle();
    // 꼭 알아야 할 것에 올린 위험 카드는 아래 목록에 다시 나오지 않아요.
    expect(await _rowLabels(tester), [
      for (final c in _ok.cards.skip(1)) c.fieldLabel,
    ]);
  });

  testWidgets('위험·주의가 없으면 파란 안내 상자를 보여주고 모두 접어 둬요', (tester) async {
    await _pump(tester, _unknown);
    expect(find.text(SummaryTab.noAttentionLine), findsOneWidget);
    expect(find.text(SummaryTab.allClearTitle), findsOneWidget);
    // unknown 목업은 선택 항목이 없어 "이건 꺼도 돼요 보기"를 숨겨요.
    expect(find.text(SummaryTab.allClearLink), findsNothing);
    expect(find.byType(SignalRow), findsNothing);
    await tester.scrollUntilVisible(
      find.text(SummaryTab.showRestLabel(6)),
      200,
      scrollable: find.byType(Scrollable).first,
    );
  });

  testWidgets('꼭 알아야 할 것 행을 누르면 근거 시트가 열려요', (tester) async {
    await _pump(tester, _ok);
    await tester.tap(find.byKey(const ValueKey('must-know-third_party')));
    await tester.pumpAndSettle();
    expect(find.byType(EvidenceSheet), findsOneWidget);
  });

  testWidgets('요약 탭: 종합 카드, 3줄 요약, 꼭 알아야 할 것, 집계, 안내를 보여줘요', (tester) async {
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
    expect(find.text(SummaryTab.mustKnowTitle), findsOneWidget);
    // 위험 카드 제목은 3줄 요약과 꼭 알아야 할 것에 한 번씩
    expect(find.text(_ok.cards.first.title), findsNWidgets(2));
    expect(find.text('선택 항목 4개는 꺼도 가입할 수 있어요'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('6개 항목 중 위험 1 · 주의 2 · 보통 2 · 확인 불가 1'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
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
    expect(find.text('개인정보 보호법 제17조 (개인정보의 제공)'), findsOneWidget);
    expect(find.text('17'), findsOneWidget);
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
    expect(find.byKey(const ValueKey('must-know-third_party')), findsOneWidget);
  });

  testWidgets('조항 번호와 안내가 없으면 줄을 숨기고, 꺼도 되는 항목이 없으면 결과로 돌아가요', (tester) async {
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
    expect(find.text(EvidenceSheet.backToResultLabel), findsOneWidget);
    expect(find.text(EvidenceSheet.showOptionalLabel), findsNothing);
  });

  testWidgets('확인 불가 시트: 점선 상자와 직접 확인하는 방법을 보여주고, 관련 법은 숨겨요', (tester) async {
    await _pump(tester, _unknown);
    await _openSheet(tester, 'third_party', result: _unknown);
    expect(find.byType(EvidenceSheet), findsOneWidget);
    expect(find.text(EvidenceSheet.noEvidence), findsOneWidget);
    expect(find.text(EvidenceSheet.checkLabel), findsOneWidget);
    expect(find.text(EvidenceSheet.searchText('third_party')), findsOneWidget);
    expect(find.text(EvidenceSheet.lawLabel), findsNothing);
    expect(find.text(EvidenceSheet.showOptionalLabel), findsNothing);
    expect(find.text(EvidenceSheet.backToResultLabel), findsOneWidget);
  });

  test('확인 불가 시트: 10개 항목 모두 검색어가 있어요', () {
    expect(
      EvidenceSheet.searchWords.keys,
      unorderedEquals(LegalBasis.byField.keys),
    );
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
        expect(
          await _rowLabels(tester),
          hasLength(result.cards.length - mustKnowCards(result).length),
        );
        expect(tester.takeException(), isNull);
        // 확인 불가가 아닌 마지막 행의 시트도 열어 봐요.
        await tester.drag(find.byType(ListView), const Offset(0, 3000));
        await tester.pumpAndSettle();
        final card = result.cards.lastWhere(
          (card) => card.level != RiskLevel.unknown,
        );
        await _openSheet(tester, card.field, result: result);
        expect(find.byType(EvidenceSheet), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('녹화를 10장만 검사했으면 위에 안내를 띄워요', (tester) async {
    await _pump(tester, _ok, notice: ResultScreen.framesNotice(10));
    expect(find.text(ResultScreen.framesNotice(10)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(360, 640), 1.5),
  ]) {
    testWidgets('이름 입력: ${size.width.toInt()} 폭, 글자 $scale배에서도 깨지지 않아요', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final unnamed = AnalysisResult.fromJson({..._ok.json, 'app_name': null});
      await _pump(
        tester,
        unnamed,
        size: size,
        notice: ResultScreen.framesNotice(10),
        onRename: (_, _) async {},
      );
      expect(find.text(AppNameForm.title), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
