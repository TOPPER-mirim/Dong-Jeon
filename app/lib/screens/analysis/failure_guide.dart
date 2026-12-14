import '../../api/analysis_event.dart';
import '../home/inspect_card.dart';

/// 실패 화면에서 할 수 있는 일
enum FailureAction {
  retry('다시 시도'),
  back('돌아가기'),
  file('다른 파일 올리기', InspectTab.file),
  link('링크로 넣기', InspectTab.link),
  text('텍스트로 넣기', InspectTab.text);

  const FailureAction(this.label, [this.tab]);

  final String label;

  /// 홈에서 열 입력 탭. null이면 홈으로 보내지 않아요.
  final InspectTab? tab;
}

/// 실패 화면의 제목·안내·버튼 (T44).
///
/// Figma(`269:6688`)에는 글자를 읽지 못한 경우만 있어요. 나머지는 같은 모양에
/// 이유에 맞는 해결 방법과 버튼을 넣어요.
class FailureGuide {
  const FailureGuide({
    this.title = defaultTitle,
    required this.body,
    this.tips = const [],
    required this.actions,
  });

  static const defaultTitle = '분석하지 못했어요';
  static const unreadableTitle = '글자를 읽지 못했어요';

  /// 워크플로우가 보내는 문구는 "확대해서 다시 캡처"라서 아래 안내와 어긋나요.
  static const unreadableBody = '흐리거나 잘린 캡처는 읽기 어려워요. 약관 글자가 다 보이게 다시 캡처해 주세요.';

  static const _recordTip = '약관이 길면 동전 버튼으로 녹화해요';
  static const _linkTip = '개인정보 처리방침 링크로 넣어도 돼요';

  final String title;
  final String body;
  final List<String> tips;

  /// 첫 번째가 흰 버튼, 두 번째가 테두리 버튼
  final List<FailureAction> actions;

  /// [canRecord]: 동전 버튼(플로팅)을 쓸 수 있는 기기인지. 웹에는 없어요.
  factory FailureGuide.of(AnalysisError error, {required bool canRecord}) {
    const retry = [FailureAction.retry, FailureAction.back];
    switch (error.kind) {
      // 다시 해도 결과가 같은 실패에는 "다시 시도"를 보여주지 않아요.
      case AnalysisFailureKind.config:
      case AnalysisFailureKind.unsupportedVersion:
        return FailureGuide(
          body: error.message,
          actions: const [FailureAction.back],
        );
      case AnalysisFailureKind.network:
        return FailureGuide(
          body: error.message,
          tips: const ['와이파이나 데이터가 켜져 있는지 확인해요', '연결되면 다시 시도를 눌러요'],
          actions: retry,
        );
      case AnalysisFailureKind.timeout:
      case AnalysisFailureKind.server:
        return FailureGuide(body: error.message, actions: retry);
      case AnalysisFailureKind.result:
        break;
    }
    return switch (error.code) {
      AnalysisErrorCode.unreadable => FailureGuide(
        title: unreadableTitle,
        body: unreadableBody,
        tips: ['화면을 확대하지 말고 원래 크기로 캡처해요', if (canRecord) _recordTip, _linkTip],
        actions: const [FailureAction.file, FailureAction.link],
      ),
      AnalysisErrorCode.notAPolicy ||
      AnalysisErrorCode.emptyInput => FailureGuide(
        body: error.message,
        tips: const ['가입할 때 나오는 동의 화면을 캡처해요', _linkTip],
        actions: const [FailureAction.file, FailureAction.link],
      ),
      AnalysisErrorCode.insufficientPolicy => FailureGuide(
        body: error.message,
        tips: [
          '동의 화면에서 "전문 보기"를 눌러 전체 내용을 열어요',
          if (canRecord) _recordTip,
          _linkTip,
        ],
        actions: const [FailureAction.link, FailureAction.file],
      ),
      AnalysisErrorCode.fetchFailed => FailureGuide(
        body: error.message,
        tips: const ['주소가 맞는지 인터넷 창에서 열어 봐요', '처리방침 화면을 캡처해서 올려도 돼요'],
        actions: const [FailureAction.text, FailureAction.file],
      ),
      AnalysisErrorCode.tooLong => FailureGuide(
        body: error.message,
        tips: const ['이용약관은 빼고 개인정보 처리방침만 골라요', '필요한 부분만 복사해서 붙여 넣어도 돼요'],
        actions: const [FailureAction.text, FailureAction.file],
      ),
      AnalysisErrorCode.internal => FailureGuide(
        body: error.message,
        actions: retry,
      ),
    };
  }
}
