import 'dart:convert';
import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/data/analyzed_lookup.dart';
import 'package:dongjeon/data/catalog.dart';
import 'package:dongjeon/screens/analysis/analysis_screen.dart';
import 'package:dongjeon/screens/analysis/result_screen.dart';
import 'package:dongjeon/screens/home/reuse_sheet.dart';
import 'package:dongjeon/screens/home_screen.dart';
import 'package:dongjeon/theme/app_theme.dart';
import 'package:dongjeon/screens/home/inspect_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 앱에 들어가는 실제 catalog
final _catalog = Catalog.fromJson(
  jsonDecode(File('assets/catalog.json').readAsStringSync())
      as Map<String, dynamic>,
);

CatalogApp _app(String id) => _catalog.apps.firstWhere((a) => a.appId == id);

/// 분석을 부르면 적어 두기만 하고 아무 이벤트도 보내지 않아요 (로딩 화면에 머물러요).
class _CountingService implements AnalysisService {
  final inputs = <AnalysisInput>[];

  @override
  Stream<AnalysisEvent> analyze(AnalysisInput input) {
    inputs.add(input);
    return const Stream.empty();
  }
}

void main() {
  test('"기타" 앱(ChatGPT 등)도 catalog에 있어서 링크로 찾을 수 있어요 (T50)', () {
    expect(
      _catalog.apps
          .where((a) => a.category == AppCategory.etc)
          .map((a) => a.appId),
      containsAll(['chatgpt', 'toss', 'kakaot', 'melon', 'naverwebtoon']),
    );
    expect(
      findAnalyzedApp(
        _catalog,
        const UrlInput('https://openai.com/ko-KR/policies/kr-privacy-policy/'),
      )?.appId,
      'chatgpt',
    );
  });

  group('같은 처리방침 주소 비교 (policyUrlKey)', () {
    test('http/https, www., 대소문자, 끝의 /, #, 언어·추적 값은 무시해요', () {
      final key = policyUrlKey('https://www.kakao.com/policy/privacy');
      for (final url in [
        'http://kakao.com/policy/privacy',
        'kakao.com/policy/privacy/',
        'https://WWW.Kakao.com/Policy/Privacy#top',
        'https://www.kakao.com/policy/privacy?utm_source=x&hl=ko',
      ]) {
        expect(policyUrlKey(url), key, reason: url);
      }
    });

    test('문서를 가르는 ? 값은 남겨요 (알라딘 pType)', () {
      expect(
        policyUrlKey(
          'https://www.aladin.co.kr/account/waccount_provision.aspx?pType=3',
        ),
        isNot(
          policyUrlKey(
            'https://www.aladin.co.kr/account/waccount_provision.aspx?pType=1',
          ),
        ),
      );
    });

    test('다른 경로·다른 사이트는 다르게 봐요', () {
      final key = policyUrlKey('https://discord.com/privacy');
      expect(policyUrlKey('https://discord.com/terms'), isNot(key));
      expect(policyUrlKey('https://discord.co/privacy'), isNot(key));
    });
  });

  group('이미 분석한 앱 찾기 (findAnalyzedApp)', () {
    test('policy_url이 있는 앱은 모두 자기 주소로 찾아져요 (서로 겹치지 않음)', () {
      final withUrl = _catalog.apps.where((a) => a.policyUrl != null).toList();
      // 무신사처럼 본문을 붙여 넣은 앱(fetch=file)은 주소가 없어요.
      expect(withUrl.length, greaterThanOrEqualTo(_catalog.apps.length - 3));
      for (final app in withUrl) {
        final found = findAnalyzedApp(_catalog, UrlInput(app.policyUrl!));
        expect(found?.appId, app.appId, reason: app.policyUrl);
      }
    });

    test('구글은 ?hl=ko 없이 넣어도 찾아요', () {
      final found = findAnalyzedApp(
        _catalog,
        const UrlInput('https://policies.google.com/privacy'),
      );
      expect(found?.appName, _app('youtube').appName);
    });

    test('앱 이름이 있으면 이름으로도 찾아요 (띄어쓰기·대소문자 무시)', () {
      final app = _catalog.apps.first;
      final name = app.appName.toUpperCase().split('').join(' ');
      final found = findAnalyzedApp(
        _catalog,
        PastedTextInput('글', appName: name),
      );
      expect(found?.appId, app.appId);
    });

    test('모르는 링크·이름 없는 텍스트는 못 찾아요', () {
      expect(
        findAnalyzedApp(
          _catalog,
          const UrlInput('https://example.com/privacy'),
        ),
        isNull,
      );
      expect(findAnalyzedApp(_catalog, const PastedTextInput('글')), isNull);
    });
  });

  group('홈에서 이미 분석한 링크를 넣으면', () {
    late _CountingService service;
    late List<AnalysisResult> saved;
    late List<AnalysisInput> looked;
    final kakao = _app('kakaotalk');

    Future<void> enterLink(WidgetTester tester, String url) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      service = _CountingService();
      saved = [];
      looked = [];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: HomeScreen(
              createService: () => service,
              findAnalyzed: (input) async {
                looked.add(input);
                return findAnalyzedApp(_catalog, input);
              },
              saveRecord: (r) async {
                saved.add(r);
                return null;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tab = find.byKey(const ValueKey('inspect-tab-link'));
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('inspect-link')), url);
      await tester.pump();
      final start = find.text(InspectCard.startLabel);
      await tester.ensureVisible(start);
      await tester.pumpAndSettle();
      await tester.tap(start);
      // 로딩 화면은 계속 움직여서 pumpAndSettle이 끝나지 않아요. 시트가 다 올라올 만큼만 넘겨요.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('안내 시트가 뜨고, 저장된 결과를 고르면 분석 없이 결과가 열려요', (tester) async {
      await enterLink(tester, 'kakao.com/policy/privacy');
      expect(find.text(ReuseSheet.title), findsOneWidget);
      expect(find.text(ReuseSheet.body(kakao)), findsOneWidget);
      expect(find.text(ReuseSheet.note), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('reuse-saved')));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(find.byType(AnalysisScreen), findsNothing);
      expect(service.inputs, isEmpty);
      expect(saved.single.appName, kakao.result.appName);
    });

    testWidgets('새로 분석하기를 고르면 평소처럼 분석해요', (tester) async {
      await enterLink(tester, kakao.policyUrl!);
      await tester.tap(find.byKey(const ValueKey('reuse-fresh')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AnalysisScreen), findsOneWidget);
      expect((service.inputs.single as UrlInput).url, kakao.policyUrl);
      expect(saved, isEmpty);
    });

    testWidgets('시트를 닫으면 아무것도 하지 않아요', (tester) async {
      await enterLink(tester, kakao.policyUrl!);
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(find.text(ReuseSheet.title), findsNothing);
      expect(find.byType(AnalysisScreen), findsNothing);
      expect(find.byType(ResultScreen), findsNothing);
      expect(service.inputs, isEmpty);
    });

    testWidgets('catalog에 없는 링크는 시트 없이 바로 분석해요', (tester) async {
      await enterLink(tester, 'example.com/privacy');
      expect(looked.single, isA<UrlInput>());
      expect(find.text(ReuseSheet.title), findsNothing);
      expect(find.byType(AnalysisScreen), findsOneWidget);
      expect(service.inputs, hasLength(1));
    });
  });
}
