import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

const _key = 'dify_user_id';

Future<String>? _cached;

/// Dify의 `user` 값. 기기마다 한 번 만드는 무작위 문자열이고
/// 개인정보는 들어가지 않아요 (`docs/api.md` 1-1).
Future<String> loadDeviceUserId() => _cached ??= _load();

Future<String> _load() async {
  try {
    final preferences = SharedPreferencesAsync();
    final saved = await preferences.getString(_key);
    if (saved != null) return saved;
    final created = newDeviceUserId();
    await preferences.setString(_key, created);
    return created;
  } catch (_) {
    // 저장소를 못 써도 분석은 되게, 앱이 켜져 있는 동안만 쓰는 값을 만들어요.
    return newDeviceUserId();
  }
}

String newDeviceUserId([Random? random]) {
  final source = random ?? Random.secure();
  final hex = List.generate(
    16,
    (_) => source.nextInt(16).toRadixString(16),
  ).join();
  return 'device-$hex';
}
