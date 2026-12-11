import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/api/dify_stream.dart';
import 'package:dongjeon/screens/analysis/can_off_tab.dart';
import 'package:dongjeon/screens/analysis/evidence_sheet.dart';
import 'package:dongjeon/screens/analysis/result_screen.dart';
import 'package:dongjeon/theme/app_theme.dart';
import 'package:dongjeon/theme/risk_level.dart';
import 'package:dongjeon/widgets/app_toggle.dart';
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

/// 화면을 새로 열어요. 키를 바꿔서 이전 화면의 상태가 이어지지 않게 해요.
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
      key: UniqueKey(),
      theme: buildAppTheme(),
      home: ResultScreen(result: result),
    ),
  );
  await tester.pumpAndSettle();
  await _selectTab(tester, ResultScreen.canOffTab);
}

Future<void> _selectTab(WidgetTester tester, int index) async {
  await tester.tap(find.text(ResultScreen.tabs[index]));
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    150,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Finder _toggleOf(String id) => find.descendant(
  of: find.byKey(ValueKey('optional-$id')),
  matching: find.byType(AppToggle),
);

bool _isOn(WidgetTester tester, Finder toggle) =>
    tester.widget<AppToggle>(toggle).value;

Future<void> _toTop(WidgetTester tester) async {
  await tester.drag(find.byType(ListView), const Offset(0, 3000));
  await tester.pumpAndSettle();
}

/// 목록은 보이는 부분만 만들어서, 맨 위부터 내려가며 찾아요.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _toTop(tester);
  await _scrollTo(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _expectCounter(WidgetTester tester, int agreed, int total) async {
  await _toTop(tester);
  final text = find.text(CanOffTab.counter(agreed, total));
  await _scrollTo(tester, text);
  expect(text, findsOneWidget);
}

OptionalItem _item(String level, List<String> fields) => OptionalItem(
  id: 'x',
  label: 'x',
  level: RiskLevel.fromCode(level),
  relatedFields: fields,
  title: 'x',
  desc: 'x',
);

void main() {
  test('끄기 추천: 주의·위험이거나 제3자·국외·광고와 관련되면 추천해요 (rules.md 5-1절)', () {
    expect(offAdvice(_item('caution', ['ads_marketing'])), (
      recommend: true,
      reason: '광고 문자·알림이 오거나, 내 기록이 광고에 쓰여요. 꺼도 앱 기능은 그대로예요.',
    ));
    expect(
      offAdvice(_item('normal', ['location', 'third_party'])).reason,
      startsWith('내 정보가 다른 회사로 넘어가요.'),
    );
    expect(
      offAdvice(_item('danger', ['retention'])).reason,
      startsWith("신호등이 '주의' 이상인 선택 항목이에요."),
    );
    expect(offAdvice(_item('normal', ['location'])), (
      recommend: false,
      reason: '이 기능을 쓸 때만 켜 두면 돼요.',
    ));
  });

  test('동의 철회 방법은 문장마다 번호를 붙여요', () {
    expect(withdrawSteps(_ok.withdrawGuide!), [
      '앱의 설정 > 개인정보 > 동의 관리에서 언제든 끌 수 있어요.',
      '고객센터(1588-0000)에 요청해도 돼요.',
    ]);
  });

  test('근거 시트에서 온 안내는 받침에 맞춰 "으로/로"를 붙여요', () {
    expect(CanOffTab.focusNotice('제3자 제공'), "근거 시트에서 '제3자 제공'으로 왔어요");
    expect(CanOffTab.focusNotice('맞춤형 광고 수신'), "근거 시트에서 '맞춤형 광고 수신'으로 왔어요");
    expect(CanOffTab.focusNotice('위치 정보'), "근거 시트에서 '위치 정보'로 왔어요");
    expect(CanOffTab.focusNotice('보유 기간'), "근거 시트에서 '보유 기간'으로 왔어요");
  });

  testWidgets('선택 항목, AI 추천, 추천 이유를 보여주고 처음엔 모두 꺼져 있어요', (tester) async {
    await _pump(tester, _ok, size: const Size(402, 1800));
    expect(find.text(CanOffTab.headline(4)), findsOneWidget);
    // ok 목업: 주의 2·위험 1은 추천, 위치(보통)는 추천 안 함
    expect(find.text(CanOffTab.recommendLine(3, 4)), findsOneWidget);
    expect(find.text(CanOffTab.guideText), findsOneWidget);
    expect(find.text(CanOffTab.counter(0, 4)), findsOneWidget);
    expect(find.text('선택'), findsNWidgets(4));
    expect(find.text(CanOffTab.recommendBadge), findsNWidgets(3));
    for (final item in _ok.optionalItems) {
      expect(find.text(item.title), findsOneWidget);
      expect(find.text(item.desc), findsOneWidget);
      expect(_isOn(tester, _toggleOf(item.id)), isFalse);
    }
    expect(
      find.textContaining('이 기능을 쓸 때만 켜 두면 돼요.', findRichText: true),
      findsOneWidget,
    );
    // 모두 꺼져 있으면 "모두 끄기"는 누를 수 없어요.
    final offAll = find.byKey(const ValueKey('optional-off-all'));
    expect(tester.widget<TextButton>(offAll).onPressed, isNull);
  });

  testWidgets('끄기 추천 배지는 글자만큼만 넓고, 카운터는 한 줄이에요', (tester) async {
    await _pump(tester, _ok, size: const Size(402, 1600));
    final badge = find.text(CanOffTab.recommendBadge).first;
    final pill = find.ancestor(of: badge, matching: find.byType(Container));
    expect(
      tester.getSize(pill.first).width,
      lessThan(tester.getSize(badge).width + 40),
    );
    final counter = find.text(CanOffTab.counter(0, 4));
    expect(tester.getSize(counter).height, lessThan(17 * 1.2 * 1.5));
  });

  testWidgets('토글하면 카운터가 바뀌고, 모두 끄기로 한 번에 꺼요', (tester) async {
    await _pump(tester, _ok);
    final ids = [for (final item in _ok.optionalItems) item.id];

    await _tap(tester, _toggleOf(ids.first));
    await _expectCounter(tester, 1, 4);

    await _tap(tester, _toggleOf(ids.first));
    await _expectCounter(tester, 0, 4);

    for (final id in ids) {
      await _tap(tester, _toggleOf(id));
    }
    await _expectCounter(tester, 4, 4);

    await _tap(tester, find.byKey(const ValueKey('optional-off-all')));
    await _expectCounter(tester, 0, 4);
  });

  testWidgets('탭을 옮겨도 고른 상태가 남고, 화면을 새로 열면 초기화돼요', (tester) async {
    await _pump(tester, _ok);
    await _tap(tester, _toggleOf(_ok.optionalItems.first.id));

    await _selectTab(tester, 0);
    await _selectTab(tester, ResultScreen.canOffTab);
    await _expectCounter(tester, 1, 4);

    await _pump(tester, _ok);
    await _expectCounter(tester, 0, 4);
  });

  testWidgets('동의 철회 방법은 접혀 있다가 누르면 번호 붙은 문장으로 펼쳐요', (tester) async {
    await _pump(tester, _ok, size: const Size(402, 1800));
    expect(find.text(CanOffTab.withdrawIntro), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('withdraw-toggle')));
    expect(find.text(CanOffTab.withdrawIntro), findsOneWidget);
    for (final step in withdrawSteps(_ok.withdrawGuide!)) {
      expect(find.text(step), findsOneWidget);
    }
  });

  testWidgets('선택 항목이 없으면 빈 화면에서 요약으로 보내고, 취소 방법을 못 찾았다고 알려요', (tester) async {
    await _pump(tester, _unknown, size: const Size(402, 1200));
    expect(find.text(CanOffTab.emptyTitle), findsOneWidget);
    expect(find.text(CanOffTab.emptyText), findsOneWidget);
    expect(find.byType(AppToggle), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('withdraw-toggle')));
    expect(find.text(CanOffTab.withdrawMissing), findsOneWidget);
    await _tap(tester, find.text(CanOffTab.emptyButton));
    expect(find.text(CanOffTab.emptyTitle), findsNothing);
  });

  testWidgets('근거 시트에서 끄러 오면 그 항목의 선택 항목만 보이고, 돌아가기로 요약에 가요', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: ResultScreen(result: _ok),
      ),
    );
    await tester.pumpAndSettle();
    // 요약의 "꼭 알아야 할 것" 위험 카드(제3자 제공) → 시트 → 꺼도 되는 항목 확인하기
    await tester.tap(find.byKey(const ValueKey('must-know-third_party')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(EvidenceSheet.showOptionalLabel));
    await tester.tap(find.text(EvidenceSheet.showOptionalLabel));
    await tester.pumpAndSettle();

    expect(find.text(CanOffTab.focusNotice('제3자 제공')), findsOneWidget);
    final related = [
      for (final i in _ok.optionalItems)
        if (i.relatedFields.contains('third_party')) i,
    ];
    expect(related, hasLength(1));
    expect(find.text(related.single.title), findsOneWidget);
    expect(find.text(CanOffTab.headline(4)), findsNothing);

    await tester.tap(find.text(CanOffTab.focusBack));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('must-know-third_party')), findsOneWidget);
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
        await _scrollTo(tester, find.text(CanOffTab.withdrawTitle));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
