import 'analysis_result.dart';

/// 로딩 화면의 4단계 (`docs/api.md` 2절)
enum AnalysisStage {
  reading(1, '이용약관을 읽고 있어요'),
  extracting(2, '개인정보 수집 항목을 확인하고 있어요.'),
  judging(3, '제3자 제공 여부를 살펴보고 있어요.'),
  summarizing(4, '분석 결과를 정리하고 있어요.');

  const AnalysisStage(this.number, this.message);

  final int number;
  final String message;

  static final _prefix = RegExp(r'^\s*\[([1-4])\]');

  /// Dify 노드 제목 앞의 `[1]`~`[4]`로 단계를 찾아요. 없으면 null.
  static AnalysisStage? fromNodeTitle(String title) {
    final match = _prefix.firstMatch(title);
    if (match == null) return null;
    return AnalysisStage.values[int.parse(match.group(1)!) - 1];
  }
}

/// 에러 코드 (`docs/api.md` 4절)
enum AnalysisErrorCode {
  emptyInput('EMPTY_INPUT', '분석할 약관을 넣어 주세요.'),
  notAPolicy('NOT_A_POLICY', '약관이나 동의 화면을 찾지 못했어요. 가입 동의 화면이 보이게 다시 캡처해 주세요.'),
  insufficientPolicy(
    'INSUFFICIENT_POLICY',
    '약관 내용이 너무 짧아서 판단하기 어려워요. 처리방침 전체 링크를 넣어 주세요.',
  ),
  fetchFailed('FETCH_FAILED', '링크를 열 수 없어요. 처리방침 내용을 복사해서 텍스트로 넣어 주세요.'),
  unreadable('UNREADABLE', '글자가 잘 보이지 않아요. 화면을 확대해서 다시 캡처해 주세요.'),
  tooLong('TOO_LONG', '약관이 너무 길어요. 개인정보 처리방침 부분만 넣어 주세요.'),
  internal('INTERNAL', '잠시 문제가 생겼어요. 조금 뒤에 다시 시도해 주세요.');

  const AnalysisErrorCode(this.code, this.defaultMessage);

  final String code;
  final String defaultMessage;

  /// 모르는 코드는 `INTERNAL`로 봐요.
  static AnalysisErrorCode fromCode(Object? code) {
    return AnalysisErrorCode.values.firstWhere(
      (e) => e.code == code,
      orElse: () => AnalysisErrorCode.internal,
    );
  }
}

/// 실패한 곳. 화면 문구는 [AnalysisError.message]를 그대로 써요.
enum AnalysisFailureKind {
  /// 분석 결과가 에러 (약관 아님, 링크 못 열기 등)
  result,

  /// 인터넷 연결 실패, 중간에 끊김
  network,

  timeout,

  /// HTTP 에러, Dify 실행 실패, 계약과 다른 응답
  server,

  /// 앱이 모르는 `schema_version`
  unsupportedVersion,

  /// `--dart-define` 설정이 빠짐
  config,
}

class AnalysisError {
  AnalysisError({
    required this.kind,
    this.code = AnalysisErrorCode.internal,
    String? message,
    this.detail,
  }) : message = message ?? code.defaultMessage;

  final AnalysisFailureKind kind;
  final AnalysisErrorCode code;

  /// 화면에 그대로 보여줄 수 있는 문장
  final String message;

  /// 개발용 설명. 화면에 보여주지 않고, 입력 원문이나 키를 담지 않아요.
  final String? detail;

  @override
  String toString() =>
      'AnalysisError(${kind.name}, ${code.code}'
      '${detail == null ? '' : ', $detail'})';
}

/// 분석 중에 나오는 이벤트.
///
/// [AnalysisProgress]가 0번 이상 나온 뒤 [AnalysisCompleted]나
/// [AnalysisFailed] 중 하나가 마지막에 한 번 나와요.
sealed class AnalysisEvent {
  const AnalysisEvent();
}

/// [stage]가 진행 중이고, 그 앞 단계는 모두 끝났어요.
final class AnalysisProgress extends AnalysisEvent {
  const AnalysisProgress(this.stage);

  final AnalysisStage stage;
}

/// 4단계가 모두 끝났어요.
final class AnalysisCompleted extends AnalysisEvent {
  const AnalysisCompleted(this.result);

  final AnalysisResult result;
}

final class AnalysisFailed extends AnalysisEvent {
  const AnalysisFailed(this.error);

  final AnalysisError error;
}
