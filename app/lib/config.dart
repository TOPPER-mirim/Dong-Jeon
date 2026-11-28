/// 빌드할 때 `--dart-define`으로 넣는 설정.
///
/// API 키나 엔드포인트는 코드에 적지 않고 이 방식으로만 주입해요 (T18).
abstract final class AppConfig {
  /// 실제 Dify 호출 없이 `assets/mock/`의 목업을 써요.
  ///
  /// `flutter run --dart-define=USE_MOCK=true`
  static const bool useMock = bool.fromEnvironment('USE_MOCK');

  /// 디버그가 아닌 빌드에서도 "공통 위젯 미리보기" 버튼을 보여줘요.
  static const bool showPreview = bool.fromEnvironment('SHOW_PREVIEW');
}
