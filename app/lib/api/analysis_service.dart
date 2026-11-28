import '../config.dart';
import 'analysis_event.dart';
import 'analysis_input.dart';
import 'device_user_id.dart';
import 'dify_analysis_service.dart';
import 'mock_analysis_service.dart';

export 'analysis_event.dart';
export 'analysis_input.dart';
export 'analysis_result.dart';

/// 모든 분석 호출(홈 입력, 플로팅 캡처·녹화)이 쓰는 서비스. 화면은 이것만 써요.
///
/// ```dart
/// final service = AnalysisService.fromConfig();
/// final subscription = service.analyze(PastedTextInput(text)).listen((event) {
///   switch (event) {
///     case AnalysisProgress(:final stage): // 로딩 단계
///     case AnalysisCompleted(:final result): // 결과 화면
///     case AnalysisFailed(:final error): // error.message 보여주기
///   }
/// });
/// subscription.cancel(); // 화면을 나가면 요청도 끊어요
/// ```
abstract interface class AnalysisService {
  /// 실패도 [AnalysisFailed] 이벤트로 알려요. 스트림 에러는 내지 않아요.
  /// 부를 때마다 새로 분석해요.
  Stream<AnalysisEvent> analyze(AnalysisInput input);

  /// `--dart-define` 설정에 맞는 서비스
  factory AnalysisService.fromConfig() {
    if (AppConfig.useMock) {
      return MockAnalysisService(
        scenario:
            MockScenario.values.asNameMap()[AppConfig.mockResult] ??
            MockScenario.ok,
      );
    }
    return DifyAnalysisService(
      baseUrl: AppConfig.difyBaseUrl,
      apiKey: AppConfig.difyApiKey,
      userId: loadDeviceUserId,
    );
  }
}
