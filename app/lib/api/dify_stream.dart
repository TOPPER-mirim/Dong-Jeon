import 'dart:convert';

import 'analysis_event.dart';
import 'analysis_result.dart';

/// SSE 응답을 한 줄씩 받아 `data` JSON으로 바꿔요.
class SseDecoder {
  final _data = <String>[];

  /// 빈 줄에서 이벤트 하나가 끝나요. 그때만 값을 돌려줘요.
  Map<String, dynamic>? addLine(String line) {
    if (line.isEmpty) return flush();
    // `event: ping`, 주석 줄 등은 쓰지 않아요.
    if (line.startsWith('data:')) {
      final value = line.substring(5);
      _data.add(value.startsWith(' ') ? value.substring(1) : value);
    }
    return null;
  }

  /// 마지막 빈 줄 없이 응답이 끝났을 때 남은 데이터를 읽어요.
  Map<String, dynamic>? flush() {
    if (_data.isEmpty) return null;
    final text = _data.join('\n');
    _data.clear();
    final json = jsonDecode(text);
    if (json is Map<String, dynamic>) return json;
    throw const FormatException('SSE data가 JSON 객체가 아니에요');
  }
}

/// Dify 스트리밍 이벤트를 [AnalysisEvent]로 바꿔요. 분석 한 번에 하나씩 만들어요.
class DifyEventInterpreter {
  /// [reached]는 이미 알린 단계예요.
  DifyEventInterpreter({AnalysisStage? reached}) : _stage = reached;

  AnalysisStage? _stage;

  /// 앱과 상관없는 이벤트면 null.
  AnalysisEvent? interpret(Map<String, dynamic> event) {
    final data = event['data'];
    switch (event['event']) {
      case 'node_started':
        final title = data is Map ? data['title'] : null;
        if (title is! String) return null;
        final stage = AnalysisStage.fromNodeTitle(title);
        // 같은 단계의 다음 노드는 알리지 않고, 단계는 뒤로 가지 않아요.
        if (stage == null || stage.number <= (_stage?.number ?? 0)) return null;
        _stage = stage;
        return AnalysisProgress(stage);
      case 'workflow_finished':
        return _finished(data);
      case 'error':
        return _serverFailure(
          'Dify error 이벤트: ${event['status']} ${event['code']}',
        );
      default:
        return null;
    }
  }

  AnalysisEvent _finished(Object? data) {
    if (data is! Map) return _serverFailure('workflow_finished에 data가 없어요');
    final status = data['status'];
    // 실패한 노드를 기본값으로 넘기면 `partial-succeeded`가 돼요
    // (`docs/dify-nodes.md`의 URL 원문 확보).
    if (status != 'succeeded' && status != 'partial-succeeded') {
      return _serverFailure('워크플로우 상태: $status');
    }
    final outputs = data['outputs'];
    return parseResult(outputs is Map ? outputs['result'] : null);
  }

  /// End 노드의 `result`를 읽어요. JSON 문자열이거나 객체예요.
  static AnalysisEvent parseResult(Object? raw) {
    try {
      final json = raw is String ? jsonDecode(raw) : raw;
      if (json is! Map<String, dynamic>) {
        return _serverFailure('result가 JSON 객체가 아니에요');
      }
      final version = json['schema_version'];
      if (version != supportedSchemaVersion) {
        return AnalysisFailed(
          AnalysisError(
            kind: AnalysisFailureKind.unsupportedVersion,
            message: '앱을 업데이트해 주세요.',
            detail: 'schema_version: $version',
          ),
        );
      }
      switch (json['status']) {
        case 'ok':
          return AnalysisCompleted(AnalysisResult.fromJson(json));
        case 'error':
          final error = json['error'];
          if (error is! Map) return _serverFailure('error 객체가 없어요');
          final message = error['message'];
          return AnalysisFailed(
            AnalysisError(
              kind: AnalysisFailureKind.result,
              code: AnalysisErrorCode.fromCode(error['code']),
              message: message is String && message.isNotEmpty ? message : null,
            ),
          );
        default:
          return _serverFailure('알 수 없는 status예요');
      }
    } on FormatException catch (e) {
      // 원문이 섞일 수 있는 e.source는 남기지 않아요.
      return _serverFailure('result 형식 오류: ${e.message}');
    }
  }

  static AnalysisFailed _serverFailure(String detail) => AnalysisFailed(
    AnalysisError(kind: AnalysisFailureKind.server, detail: detail),
  );
}
