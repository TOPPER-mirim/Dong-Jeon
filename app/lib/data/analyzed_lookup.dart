import '../api/analysis_input.dart';
import 'catalog.dart';

/// 이미 분석한 앱 찾기 (T37). 찾으면 Dify를 부르지 않고 저장된 결과를 보여줄 수 있어요.
///
/// 일치 기준 (`docs/batch-analyze.md` "분석 결과 재사용"):
/// - 링크: catalog의 `policy_url`과 같은 주소 ([policyUrlKey]로 비교)
/// - 앱 이름: 입력에 앱 이름이 있을 때만 (지금은 링크 입력에 이름이 없어서 쓰이지 않아요)
CatalogApp? findAnalyzedApp(Catalog catalog, AnalysisInput input) {
  if (input is UrlInput) {
    final key = policyUrlKey(input.url);
    if (key != null) {
      for (final app in catalog.apps) {
        final policy = app.policyUrl;
        if (policy != null && policyUrlKey(policy) == key) return app;
      }
    }
  }
  final name = input.appName;
  if (name != null && name.trim().isNotEmpty) {
    final key = searchKey(name);
    for (final app in catalog.apps) {
      if (searchKey(app.appName) == key) return app;
    }
  }
  return null;
}

/// 홈에서 쓰는 기본 찾기. catalog를 못 읽으면 그냥 새로 분석해요.
Future<CatalogApp?> findAnalyzedInCatalog(AnalysisInput input) async {
  if (input is! UrlInput && input.appName == null) return null;
  try {
    return findAnalyzedApp(await Catalog.load(), input);
  } catch (_) {
    return null;
  }
}

/// 언어·광고 추적처럼 같은 문서를 가리키는 데 상관없는 주소 뒷부분
const _ignoredQuery = {'hl', 'lang', 'locale', 'ref', 'fbclid', 'gclid'};

/// 같은 처리방침인지 비교하는 열쇠. 주소가 아니면 null.
///
/// `http`/`https`, `www.`, 대소문자, 끝의 `/`, `#` 뒤, 언어·추적용 `?` 값은 무시하고
/// 나머지 `?` 값(예: 알라딘 `pType=3`)은 문서를 가르니 남겨요.
String? policyUrlKey(String url) {
  final text = url.trim();
  final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  if (uri == null || uri.host.isEmpty) return null;
  var host = uri.host.toLowerCase();
  if (host.startsWith('www.')) host = host.substring(4);
  var path = uri.path.toLowerCase();
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  final query = [
    for (final e in uri.queryParameters.entries)
      if (!_ignoredQuery.contains(e.key.toLowerCase()) &&
          !e.key.toLowerCase().startsWith('utm_'))
        '${e.key.toLowerCase()}=${e.value}',
  ]..sort();
  return query.isEmpty ? '$host$path' : '$host$path?${query.join('&')}';
}
