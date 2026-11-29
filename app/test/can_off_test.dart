import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/api/dify_stream.dart';
import 'package:dongjeon/screens/analysis/can_off_tab.dart';
import 'package:dongjeon/screens/analysis/result_screen.dart';
import 'package:dongjeon/theme/app_theme.dart';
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

final _allToggle = find.byKey(const ValueKey('optional-all'));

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

/// 맨 위에서 카운터와 전체 토글을 확인해요. 모두 골랐을 때만 전체 토글이 켜져요.
Future<void> _expectCounter(WidgetTester tester, int agreed, int total) async {
  await _toTop(tester);
  expect(_isOn(tester, _allToggle), agreed == total);
  final text = find.text(CanOffTab.counter(agreed, total));
  await _scrollTo(tester, text);
  expect(text, findsOneWidget);
}

void main() {
  testWidgets('선택 항목, 안내, 동의 취소 방법을 보여주고 처음엔 모두 꺼져 있어요', (tester) async {
    await _pump(tester, _ok, size: const Size(402, 1400));
    expect(find.text(CanOffTab.headline(4)), findsOneWidget);
    expect(find.text(CanOffTab.guideText), findsOneWidget);
    expect(find.text(CanOffTab.counter(0, 4)), findsOneWidget);
    expect(find.text('선택'), findsNWidgets(4));
    for (final item in _ok.optionalItems) {
      expect(find.text(item.title), findsOneWidget);
      expect(find.text(item.desc), findsOneWidget);
      expect(_isOn(tester, _toggleOf(item.id)), isFalse);
    }
    expect(_isOn(tester, _allToggle), isFalse);
    expect(find.text(_ok.withdrawGuide!), findsOneWidget);
    expect(find.text(_ok.disclaimer), findsOneWidget);
  });

  testWidgets('토글하면 카운터가 바뀌고, 모두 켜야 전체 토글이 켜져요', (tester) async {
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
  });

  testWidgets('전체 토글은 모두 켜고 모두 꺼요. 일부만 켜진 상태에서는 모두 켜요', (tester) async {
    await _pump(tester, _ok);

    await _tap(tester, _toggleOf(_ok.optionalItems.first.id));
    await _tap(tester, _allToggle);
    await _expectCounter(tester, 4, 4);

    await _tap(tester, _allToggle);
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

  testWidgets('선택 항목이 없으면 직접 확인하라고 안내하고, 취소 방법을 못 찾았다고 알려요', (tester) async {
    await _pump(tester, _unknown);
    expect(find.text(CanOffTab.emptyTitle), findsOneWidget);
    expect(find.text(CanOffTab.emptyText), findsOneWidget);
    expect(find.text(CanOffTab.withdrawMissing), findsOneWidget);
    expect(find.byType(AppToggle), findsNothing);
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
