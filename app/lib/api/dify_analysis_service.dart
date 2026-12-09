import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'analysis_service.dart';
import 'dify_stream.dart';

/// 대기 시간 한도
class DifyTimeouts {
  const DifyTimeouts({
    this.upload = const Duration(seconds: 90),
    this.response = const Duration(seconds: 30),
    this.idle = const Duration(seconds: 60),
    this.total = const Duration(minutes: 10),
  });

  /// 파일 하나 올리기
  final Duration upload;

  /// 분석 요청을 보내고 응답이 시작될 때까지
  final Duration response;

  /// 스트리밍 중에 아무것도 오지 않는 시간 (Dify는 중간에 ping을 보내요)
  final Duration idle;

  /// 분석 한 번 전체. 캡처는 한 장씩 읽어서 장수가 많으면 오래 걸려요.
  final Duration total;
}

/// 실제 Dify 워크플로우를 호출해요 (`docs/api.md` 1절).
class DifyAnalysisService implements AnalysisService {
  DifyAnalysisService({
    required this.baseUrl,
    required String apiKey,
    required Future<String> Function() userId,
    http.Client Function()? clientFactory,
    this.timeouts = const DifyTimeouts(),
  }) : _apiKey = apiKey,
       _userId = userId,
       _clientFactory = clientFactory ?? http.Client.new;

  /// `.../v1`까지의 주소
  final String baseUrl;
  final String _apiKey;
  final Future<String> Function() _userId;
  final http.Client Function() _clientFactory;
  final DifyTimeouts timeouts;

  @override
  Stream<AnalysisEvent> analyze(AnalysisInput input) {
    // 완료하면 진행 중인 HTTP 요청이 끊겨요.
    final abort = Completer<void>();
    void abortRequests() {
      if (!abort.isCompleted) abort.complete();
    }

    late final StreamController<AnalysisEvent> controller;
    controller = StreamController<AnalysisEvent>(
      onListen: () async {
        var timedOut = false;
        final deadline = Timer(timeouts.total, () {
          timedOut = true;
          abortRequests();
        });
        final client = _clientFactory();
        final run = _RunState();
        try {
          await _run(client, input, abort.future, controller.add, run);
        } catch (e) {
          controller.add(AnalysisFailed(_toError(e, timedOut: timedOut)));
        } finally {
          deadline.cancel();
          abortRequests();
          client.close();
          unawaited(controller.close());
          // 연결을 끊어도 Dify는 워크플로우를 끝까지 돌려서 비용이 나가요.
          // 결과를 받기 전에 그만뒀으면 (화면 나가기, 시간 초과) 서버에도 멈추라고 알려요.
          final taskId = run.taskId;
          final user = run.user;
          if (taskId != null && user != null && !run.ended) {
            unawaited(_stop(taskId, user));
          }
        }
      },
      // 화면을 나가서 구독을 끊으면 요청도 끊어요.
      onCancel: abortRequests,
    );
    return controller.stream;
  }

  Future<void> _run(
    http.Client client,
    AnalysisInput input,
    Future<void> abort,
    void Function(AnalysisEvent) emit,
    _RunState run,
  ) async {
    if (input.isEmpty) {
      emit(
        AnalysisFailed(
          AnalysisError(
            kind: AnalysisFailureKind.result,
            code: AnalysisErrorCode.emptyInput,
          ),
        ),
      );
      return;
    }
    if (input is ImagesInput && input.images.length > ImagesInput.maxImages) {
      emit(
        AnalysisFailed(
          AnalysisError(
            kind: AnalysisFailureKind.result,
            code: AnalysisErrorCode.tooLong,
            message: '캡처는 ${ImagesInput.maxImages}장까지 넣을 수 있어요.',
          ),
        ),
      );
      return;
    }
    if (baseUrl.isEmpty || _apiKey.isEmpty) {
      emit(
        AnalysisFailed(
          AnalysisError(
            kind: AnalysisFailureKind.config,
            detail: '--dart-define으로 DIFY_BASE_URL과 DIFY_API_KEY를 넣어 주세요',
          ),
        ),
      );
      return;
    }

    final user = await _userId();
    run.user = user;

    final fileIds = <String>[];
    AnalysisStage? reached;
    if (input is FileInput) {
      // 파일을 올리는 동안에도 로딩 화면이 1단계를 보여주게 해요.
      reached = AnalysisStage.reading;
      emit(AnalysisProgress(reached));
      // 장 순서가 곧 원문 순서라서 한 장씩 차례로 올려요.
      for (final file in input.files) {
        fileIds.add(await _upload(client, file, user, abort));
      }
    }

    final request =
        http.AbortableRequest(
            'POST',
            _endpoint('workflows/run'),
            abortTrigger: abort,
          )
          ..headers.addAll({
            'Authorization': 'Bearer $_apiKey',
            'Content-Type': 'application/json',
            'Accept': 'text/event-stream',
          })
          ..body = jsonEncode({
            'inputs': _inputs(input, fileIds),
            'response_mode': 'streaming',
            'user': user,
          });
    final response = await client.send(request).timeout(timeouts.response);
    _checkStatus(response.statusCode, '분석 요청');

    final decoder = SseDecoder();
    final interpreter = DifyEventInterpreter(reached: reached);

    /// 마지막 이벤트까지 보냈으면 true
    bool handle(Map<String, dynamic>? json) {
      if (json == null) return false;
      // 모든 이벤트에 같은 task_id가 붙어 와요 (멈추기 요청에 씀).
      final taskId = json['task_id'];
      if (taskId is String && taskId.isNotEmpty) run.taskId ??= taskId;
      final event = interpreter.interpret(json);
      if (event == null) return false;
      emit(event);
      final last = event is! AnalysisProgress;
      if (last) run.ended = true;
      return last;
    }

    final lines = response.stream
        .timeout(timeouts.idle)
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (handle(decoder.addLine(line))) return;
    }
    if (handle(decoder.flush())) return;
    emit(
      AnalysisFailed(
        AnalysisError(
          kind: AnalysisFailureKind.network,
          detail: '결과를 받기 전에 응답이 끝났어요',
        ),
      ),
    );
  }

  /// 파일을 올리고 `upload_file_id`를 받아요.
  Future<String> _upload(
    http.Client client,
    UploadFile file,
    String user,
    Future<void> abort,
  ) async {
    final request =
        http.AbortableMultipartRequest(
            'POST',
            _endpoint('files/upload'),
            abortTrigger: abort,
          )
          ..headers['Authorization'] = 'Bearer $_apiKey'
          ..fields['user'] = user
          ..files.add(
            http.MultipartFile.fromBytes(
              'file',
              file.bytes,
              filename: file.filename,
              contentType: MediaType.parse(file.resolvedMimeType),
            ),
          );
    final response = await client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(timeouts.upload);
    _checkStatus(response.statusCode, '파일 올리기');
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final id = body is Map ? body['id'] : null;
    if (id is String && id.isNotEmpty) return id;
    throw const FormatException('업로드 응답에 id가 없어요');
  }

  /// 돌고 있는 워크플로우를 멈춰요 (`docs/api.md` 1절 "분석 멈추기").
  /// 화면은 이미 떠났으니 실패해도 알리지 않아요. 결과를 기다리지 않고 보내기만 해요.
  Future<void> _stop(String taskId, String user) async {
    final client = _clientFactory();
    try {
      await client
          .post(
            _endpoint('workflows/tasks/${Uri.encodeComponent(taskId)}/stop'),
            headers: {
              'Authorization': 'Bearer $_apiKey',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'user': user}),
          )
          .timeout(timeouts.response);
    } catch (_) {
      // 멈추지 못해도 Dify는 제한 시간이 지나면 스스로 끝내요.
    } finally {
      client.close();
    }
  }

  /// Start 노드 입력. `images`, `video`, `url`, `text` 중 하나만 채우고
  /// 안 쓰는 변수는 빼요.
  Map<String, Object> _inputs(AnalysisInput input, List<String> fileIds) {
    Map<String, String> uploaded(String id) => {
      'type': input.sourceType.name,
      'transfer_method': 'local_file',
      'upload_file_id': id,
    };

    return {
      ...switch (input) {
        ImagesInput() => {'images': fileIds.map(uploaded).toList()},
        VideoInput() => {'video': uploaded(fileIds.single)},
        UrlInput(:final url) => {'url': url.trim()},
        PastedTextInput(:final text) => {'text': text},
      },
      'app_name': input.appName?.trim() ?? '',
    };
  }

  Uri _endpoint(String path) =>
      Uri.parse('${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/$path');

  void _checkStatus(int status, String step) {
    if (status >= 200 && status < 300) return;
    throw _HttpStatusException('$step: HTTP $status');
  }

  AnalysisError _toError(Object error, {required bool timedOut}) {
    // 예외 문자열에는 주소나 원문이 섞일 수 있어서 종류만 남겨요.
    final (kind, detail) = switch (error) {
      _ when timedOut => (AnalysisFailureKind.timeout, '전체 시간 초과'),
      TimeoutException() => (AnalysisFailureKind.timeout, '응답 시간 초과'),
      http.ClientException() => (AnalysisFailureKind.network, '연결 실패'),
      _HttpStatusException(:final message) => (
        AnalysisFailureKind.server,
        message,
      ),
      _ => (AnalysisFailureKind.server, '${error.runtimeType}'),
    };
    return AnalysisError(kind: kind, detail: detail);
  }
}

/// 분석 한 번의 서버 쪽 상태
class _RunState {
  /// 워크플로우 실행 ID. 첫 이벤트를 받아야 알 수 있어요.
  String? taskId;
  String? user;

  /// 결과(완료 또는 실패) 이벤트를 받았으면 true. 이미 끝난 실행은 멈출 필요가 없어요.
  bool ended = false;
}

class _HttpStatusException implements Exception {
  const _HttpStatusException(this.message);

  final String message;
}
