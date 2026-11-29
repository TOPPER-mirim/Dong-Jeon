import 'dart:convert';

import 'package:flutter/services.dart';

/// 목업 파일. 원본은 `docs/mock/`이고, `assets/mock/`은 그 복사본이에요.
/// (두 폴더가 달라지면 `flutter test`가 실패해요.)
///
/// 결과 모델은 T18에서 만들어요. 여기서는 원본 JSON만 읽어요.
abstract final class MockAssets {
  static const resultOk = 'assets/mock/result_ok.json';
  static const resultUnknown = 'assets/mock/result_unknown.json';
  static const resultError = 'assets/mock/result_error.json';
  static const streamEvents = 'assets/mock/stream_events.txt';
  static const catalog = 'assets/mock/catalog.json';

  static Future<Map<String, dynamic>> loadJson(
    String path, {
    AssetBundle? bundle,
  }) async {
    final text = await (bundle ?? rootBundle).loadString(path);
    return jsonDecode(text) as Map<String, dynamic>;
  }
}
