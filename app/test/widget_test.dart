import 'dart:io';

import 'package:dongjeon/app.dart';
import 'package:dongjeon/data/mock_assets.dart';
import 'package:dongjeon/screens/dev/widget_preview_screen.dart';
import 'package:dongjeon/screens/home/home_assets.dart';
import 'package:dongjeon/screens/splash_screen.dart';
import 'package:dongjeon/theme/risk_level.dart';
import 'package:dongjeon/widgets/app_icons.dart';
import 'package:dongjeon/widgets/app_toggle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 디자인 프레임 크기(402×874)의 휴대폰 화면으로 맞춰요.
void usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('스플래시 다음에 홈이 나오고 탭 3개를 오갈 수 있어요', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(const DongjeonApp());
    expect(find.byType(SplashScreen), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('무엇을 분석할까요?'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('gnb-history')));
    await tester.pumpAndSettle();
    expect(find.text('아직 분석 기록이 없어요'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('gnb-explore')));
    await tester.pumpAndSettle();
    expect(find.text('앱 이름으로 찾기'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('gnb-home')));
    await tester.pumpAndSettle();
    expect(find.text('무엇을 분석할까요?'), findsOneWidget);
  });

  testWidgets('다른 탭에서 뒤로가기를 누르면 홈으로 가요', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(const DongjeonApp(splashDuration: Duration.zero));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('gnb-explore')));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('무엇을 분석할까요?'), findsOneWidget);
  });

  testWidgets('웹: PC처럼 넓으면 모바일 폭으로 가운데, 휴대폰 폭이면 꽉 채워요 (T31)', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpWidget(
      const DongjeonApp(splashDuration: Duration.zero, mobileFrame: true),
    );
    await tester.pumpAndSettle();
    final home = find.text('무엇을 분석할까요?');
    expect(home, findsOneWidget);
    final scaffold = tester.getRect(find.byType(Scaffold).first);
    expect(scaffold.width, MobileFrame.maxWidth);
    expect(scaffold.center.dx, 640);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(Scaffold).first).width, 390);
    expect(tester.takeException(), isNull);
  });

  testWidgets('공통 위젯 미리보기가 좁은 화면에서도 깨지지 않아요', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: WidgetPreviewScreen()));
    await tester.pumpAndSettle();
    final list = find.byType(Scrollable).first;
    // 끝까지 내리면서 넘침(overflow) 오류가 없는지 확인해요.
    for (var i = 0; i < 12; i++) {
      await tester.drag(list, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('토글은 누르면 반대 값을 알려줘요', (tester) async {
    bool? changed;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: AppToggle(value: false, onChanged: (v) => changed = v),
        ),
      ),
    );
    await tester.tap(find.byType(AppToggle));
    expect(changed, isTrue);
  });

  test('등급 코드는 api.md 값과 같고, 모르는 값은 확인 불가예요', () {
    expect(RiskLevel.fromCode('normal'), RiskLevel.normal);
    expect(RiskLevel.fromCode('caution'), RiskLevel.caution);
    expect(RiskLevel.fromCode('danger'), RiskLevel.danger);
    expect(RiskLevel.fromCode('unknown'), RiskLevel.unknown);
    expect(RiskLevel.fromCode('green'), RiskLevel.unknown);
    expect(RiskLevel.fromCode(null), RiskLevel.unknown);
  });

  testWidgets('코드가 가리키는 에셋이 모두 앱에 들어 있어요', (tester) async {
    const paths = [
      AppIconAssets.tabHomeOn,
      AppIconAssets.tabHomeOffSquare,
      AppIconAssets.tabHomeOffMark,
      AppIconAssets.tabHistoryOn,
      AppIconAssets.tabHistoryOff,
      AppIconAssets.tabExploreOn,
      AppIconAssets.tabExploreOff,
      AppIconAssets.arrowRight,
      AppIconAssets.search,
      AppIconAssets.searchTyping,
      AppIconAssets.searchResult,
      AppIconAssets.filter,
      AppIconAssets.filterOn,
      AppIconAssets.closeSquare,
      AppIconAssets.sheetHandle,
      'assets/splash/background_glow.svg',
      'assets/splash/face.png',
      'assets/fonts/LICENSE-Pretendard.txt',
      'assets/fonts/LICENSE-JalnanGothic.txt',
      MockAssets.resultOk,
      MockAssets.resultUnknown,
      MockAssets.resultError,
      MockAssets.streamEvents,
      ...HomeAssets.all,
    ];
    final all = [
      ...paths,
      for (final level in RiskLevel.values) level.characterAsset,
    ];
    await tester.runAsync(() async {
      for (final path in all) {
        final data = await DefaultAssetBundle.of(
          tester.binding.rootElement!,
        ).load(path);
        expect(data.lengthInBytes, greaterThan(0), reason: path);
      }
    });
  });

  test('assets/mock은 docs/mock과 같은 내용이에요', () {
    final source = Directory('../docs/mock').listSync().whereType<File>();
    expect(source, isNotEmpty);
    for (final file in source) {
      final name = file.uri.pathSegments.last;
      String read(File f) => f.readAsStringSync().replaceAll('\r\n', '\n');
      expect(
        read(File('assets/mock/$name')),
        read(file),
        reason: '$name: docs/mock을 고쳤으면 assets/mock에도 복사하세요',
      );
    }
  });
}
