import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dongjeon/api/analysis_service.dart';
import 'package:dongjeon/api/device_user_id.dart';
import 'package:dongjeon/api/dify_analysis_service.dart';
import 'package:dongjeon/api/dify_stream.dart';
import 'package:dongjeon/api/mock_analysis_service.dart';
import 'package:dongjeon/theme/risk_level.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// 가짜 시간에서도 바로 읽히는 에셋 번들
class _FileBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) =>
      SynchronousFuture(ByteData.sublistView(File(key).readAsBytesSync()));

  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      SynchronousFuture(File(key).readAsStringSync());
}

Map<String, dynamic> readMock(String name) =>
    jsonDecode(File('../docs/mock/$name').readAsStringSync())
        as Map<String, dynamic>;

String sse(Map<String, Object?> event) => 'data: ${jsonEncode(event)}\n\n';

String nodeStarted(String title) => sse({
  'event': 'node_started',
  'data': {'title': title},
});

String finished(Object? result, {String status = 'succeeded'}) => sse({
  'event': 'workflow_finished',
  'data': {
    'status': status,
    'outputs': {'result': result},
  },
});

/// 정상 흐름. `result`는 JSON 문자열로 보내요.
String okStream() => [
  sse({'event': 'workflow_started', 'data': <String, Object>{}}),
  nodeStarted('시작'),
  nodeStarted('[1] 입력 판별'),
  nodeStarted('[1] 원문 확보 - 텍스트'),
  nodeStarted('[2] 항목 추출'),
  'event: ping\n\n',
  nodeStarted('[3] 근거 검증'),
  nodeStarted('[3] 신호등 판정'),
  nodeStarted('[4] 요약 생성'),
  nodeStarted('[4] 결과 조립'),
  finished(jsonEncode(readMock('result_ok.json'))),
].join();

/// 이벤트를 비교하기 쉬운 글자로 바꿔요.
String describe(AnalysisEvent event) => switch (event) {
  AnalysisProgress(:final stage) => '${stage.number}',
  AnalysisCompleted() => 'done',
  AnalysisFailed(:final error) => '${error.kind.name}:${error.code.code}',
};

DifyAnalysisService service(
  http.Client client, {
  String baseUrl = 'https://dify.example/v1/',
  String apiKey = 'test-key',
  DifyTimeouts timeouts = const DifyTimeouts(),
}) => DifyAnalysisService(
  baseUrl: baseUrl,
  apiKey: apiKey,
  userId: () async => 'device-test',
  clientFactory: () => client,
  timeouts: timeouts,
);

/// [body]를 잘게 잘라 보내는 가짜 서버. 한글이 중간에 잘리는 경우도 확인해요.
http.Client streamingClient(String body, {int status = 200, int chunk = 7}) {
  return MockClient.streaming((request, bodyStream) async {
    await bodyStream.drain<void>();
    final bytes = utf8.encode(body);
    return http.StreamedResponse(
      Stream.fromIterable([
        for (var i = 0; i < bytes.length; i += chunk)
          bytes.sublist(i, i + chunk > bytes.length ? bytes.length : i + chunk),
      ]),
      status,
    );
  });
}

/// [first]를 보낸 뒤 [rest]를 이어 보내요.
Stream<List<int>> _thenRest(List<int> first, Stream<List<int>> rest) async* {
  yield first;
  yield* rest;
}

Future<List<AnalysisEvent>> run(
  AnalysisService service, [
  AnalysisInput input = const PastedTextInput('개인정보 처리방침'),
]) => service.analyze(input).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('결과 모델', () {
    test('result_ok.json을 읽어요', () {
      final json = readMock('result_ok.json');
      final result = AnalysisResult.fromJson(json);

      expect(result.appName, 'OO마켓');
      expect(result.displayName, 'OO마켓');
      expect(result.analyzedAt, DateTime(2026, 11, 27));
      expect(result.category, AppCategory.shopping);
      expect(result.category.label, '쇼핑');
      expect(result.sourceType, SourceType.image);
      expect(result.overall, RiskLevel.caution);
      expect(result.summary, hasLength(3));
      expect(result.levelCounts, {
        RiskLevel.normal: 1,
        RiskLevel.caution: 2,
        RiskLevel.danger: 2,
        RiskLevel.unknown: 1,
      });
      expect(result.cards, hasLength(result.shownCount));
      expect(
        result.cards.map((c) => c.field),
        (json['cards'] as List).map((c) => (c as Map)['field']),
        reason: '카드 순서를 바꾸지 않아요',
      );
      expect(result.cards.first.evidence.first.article, '제5조 ②');
      expect(result.optionalItems, hasLength(result.optionalCount));
      expect(result.metrics.collectedItemCount, 18);
      expect(result.metrics.thirdPartyCount, 3);
      expect(result.extracted['fields'], isA<Map<String, dynamic>>());
      expect(result.disclaimer, isNotEmpty);
    });

    test('result_unknown.json을 읽어요', () {
      final result = AnalysisResult.fromJson(readMock('result_unknown.json'));
      expect(result.withdrawGuide, isNull);
      expect(result.cards.any((c) => c.level == RiskLevel.unknown), isTrue);
    });

    test('이름이 없으면 "이름 모를 앱", 모르는 카테고리는 기타예요', () {
      final result = AnalysisResult.fromJson(
        readMock('result_ok.json')
          ..['app_name'] = null
          ..['category'] = 'music',
      );
      expect(result.displayName, '이름 모를 앱');
      expect(result.category, AppCategory.etc);
    });

    test('필수 필드가 없으면 FormatException이에요', () {
      for (final key in ['summary', 'cards', 'app_name', 'metrics']) {
        expect(
          () =>
              AnalysisResult.fromJson(readMock('result_ok.json')..remove(key)),
          throwsFormatException,
          reason: key,
        );
      }
    });

    test('result_error.json은 실패 이벤트가 돼요', () {
      final json = readMock('result_error.json');
      final event = DifyEventInterpreter.parseResult(json) as AnalysisFailed;
      expect(event.error.kind, AnalysisFailureKind.result);
      expect(event.error.code, AnalysisErrorCode.notAPolicy);
      expect(event.error.message, (json['error'] as Map)['message']);
    });

    test('에러 코드 문구는 api.md 표와 같아요', () {
      final doc = File('../docs/api.md').readAsStringSync();
      for (final code in AnalysisErrorCode.values) {
        final row = RegExp(
          '^\\| `${code.code}` \\|[^|]*\\| (.+?) \\|\\s*\$',
          multiLine: true,
        ).firstMatch(doc);
        expect(row?.group(1), code.defaultMessage, reason: code.code);
      }
    });

    test('모르는 schema_version은 앱 업데이트를 안내해요', () {
      final event =
          DifyEventInterpreter.parseResult(
                readMock('result_ok.json')..['schema_version'] = '2.0',
              )
              as AnalysisFailed;
      expect(event.error.kind, AnalysisFailureKind.unsupportedVersion);
      expect(event.error.message, '앱을 업데이트해 주세요.');
    });
  });

  group('목업 모드', () {
    Future<List<String>> runMock(MockScenario scenario) async {
      final events = await run(
        MockAnalysisService(scenario: scenario, stepDelay: Duration.zero),
      );
      return events.map(describe).toList();
    }

    test('4단계 뒤에 결과가 나와요', () async {
      expect(await runMock(MockScenario.ok), ['1', '2', '3', '4', 'done']);
      expect(await runMock(MockScenario.unknown), ['1', '2', '3', '4', 'done']);
    });

    test('에러 목업은 실패로 끝나요', () async {
      expect(await runMock(MockScenario.error), ['1', 'result:NOT_A_POLICY']);
    });

    testWidgets('단계 이벤트는 시간차로 나와요', (tester) async {
      final events = <String>[];
      MockAnalysisService(
            stepDelay: const Duration(seconds: 1),
            bundle: _FileBundle(),
          )
          .analyze(const UrlInput('https://example.com'))
          .listen((e) => events.add(describe(e)));
      await tester.pump();
      expect(events, ['1']);
      await tester.pump(const Duration(seconds: 1));
      expect(events, ['1', '2']);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(events, ['1', '2', '3', '4', 'done']);
    });
  });

  group('Dify 호출', () {
    test('텍스트는 업로드 없이 streaming으로 실행해요', () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response.bytes(utf8.encode(okStream()), 200);
      });

      final events = await run(
        service(client),
        const PastedTextInput('약관 원문', appName: ' OO마켓 '),
      );

      expect(events.map(describe), ['1', '2', '3', '4', 'done']);
      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.toString(), 'https://dify.example/v1/workflows/run');
      expect(request.headers['Authorization'], 'Bearer test-key');
      expect(jsonDecode(request.body), {
        'inputs': {'text': '약관 원문', 'app_name': 'OO마켓'},
        'response_mode': 'streaming',
        'user': 'device-test',
      });
    });

    test('URL은 url 입력만 채워요', () async {
      late Map<String, dynamic> body;
      final client = MockClient((request) async {
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response.bytes(utf8.encode(okStream()), 200);
      });
      await run(service(client), const UrlInput(' https://a.example/p '));
      expect(body['inputs'], {'url': 'https://a.example/p', 'app_name': ''});
    });

    UploadFile file(String name) =>
        UploadFile(bytes: Uint8List.fromList([1, 2]), filename: name);

    List<UploadFile> pages(int count) => [
      for (var i = 0; i < count; i++) file('$i.png'),
    ];

    /// 올린 파일(이름과 형식), 실행 요청의 inputs, 이벤트를 모아요.
    Future<(List<String>, Object?, List<String>)> upload(
      FileInput input,
    ) async {
      final uploads = <String>[];
      Object? inputs;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('files/upload')) {
          final multipart = latin1.decode(request.bodyBytes);
          expect(multipart, contains('name="user"'));
          expect(multipart, contains('device-test'));
          final name = RegExp('filename="([^"]+)"').firstMatch(multipart)![1]!;
          final sent = input.files.singleWhere((f) => f.filename == name);
          expect(multipart, contains('content-type: ${sent.resolvedMimeType}'));
          uploads.add('$name ${sent.resolvedMimeType}');
          return http.Response('{"id": "id-$name"}', 201);
        }
        inputs = (jsonDecode(request.body) as Map)['inputs'];
        return http.Response.bytes(utf8.encode(okStream()), 200);
      });
      final events = await run(service(client), input);
      return (uploads, inputs, events.map(describe).toList());
    }

    Map<String, String> uploaded(String type, String name) => {
      'type': type,
      'transfer_method': 'local_file',
      'upload_file_id': 'id-$name',
    };

    test('캡처 여러 장은 순서대로 올리고 images로 실행해요', () async {
      final (uploads, inputs, events) = await upload(
        ImagesInput([file('2.PNG'), file('1.jpg')]),
      );
      expect(uploads, ['2.PNG image/png', '1.jpg image/jpeg']);
      expect(inputs, {
        'images': [uploaded('image', '2.PNG'), uploaded('image', '1.jpg')],
        'app_name': '',
      });
      expect(events, ['1', '2', '3', '4', 'done']);
    });

    test('영상은 video로 실행해요', () async {
      final (uploads, inputs, _) = await upload(VideoInput(file('a.mp4')));
      expect(uploads, ['a.mp4 video/mp4']);
      expect(inputs, {'video': uploaded('video', 'a.mp4'), 'app_name': ''});
    });

    test('캡처는 10장까지만 받고, 넘으면 올리지 않아요', () async {
      final (uploads, _, events) = await upload(ImagesInput(pages(10)));
      expect(uploads, hasLength(10));
      expect(events.last, 'done');

      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('', 200);
      });
      final tooMany = await run(service(client), ImagesInput(pages(11)));
      expect(tooMany.map(describe), ['result:TOO_LONG']);
      final none = await run(service(client), const ImagesInput([]));
      expect(none.map(describe), ['result:EMPTY_INPUT']);
      expect(calls, 0);
    });

    test('응답이 잘게 나뉘어 와도 읽어요', () async {
      for (final chunk in [1, 7, 4096]) {
        final events = await run(
          service(streamingClient(okStream(), chunk: chunk)),
        );
        expect(events.map(describe), ['1', '2', '3', '4', 'done']);
        expect((events.last as AnalysisCompleted).result.appName, 'OO마켓');
      }
    });

    test('result가 객체이거나 partial-succeeded여도 읽어요', () async {
      final body = finished(
        readMock('result_ok.json'),
        status: 'partial-succeeded',
      );
      final events = await run(service(streamingClient(body)));
      expect(events.map(describe), ['done']);
    });

    test('마지막 빈 줄이 없어도 결과를 읽어요', () async {
      final events = await run(
        service(streamingClient(okStream().trimRight())),
      );
      expect(describe(events.last), 'done');
    });

    test('약관이 아니면 NOT_A_POLICY예요', () async {
      final body =
          nodeStarted('[1] 입력 검사') +
          nodeStarted('[4] 에러 응답') +
          finished(jsonEncode(readMock('result_error.json')));
      final events = await run(service(streamingClient(body)));
      expect(events.map(describe), ['1', '4', 'result:NOT_A_POLICY']);
    });

    for (final (name, body, status, expected) in [
      ('HTTP 에러', '{"code": "unauthorized"}', 401, 'server:INTERNAL'),
      ('Dify 실행 실패', finished(null, status: 'failed'), 200, 'server:INTERNAL'),
      (
        'Dify error 이벤트',
        sse({'event': 'error', 'status': 500, 'code': 'x'}),
        200,
        'server:INTERNAL',
      ),
      ('result가 없는 응답', finished(null), 200, 'server:INTERNAL'),
      ('JSON이 아닌 result', finished('{깨짐'), 200, 'server:INTERNAL'),
      ('깨진 SSE', 'data: {깨짐\n\n', 200, 'server:INTERNAL'),
      ('중간에 끝난 응답', nodeStarted('[1] 입력 판별'), 200, 'network:INTERNAL'),
    ]) {
      test('$name → $expected', () async {
        final events = await run(
          service(streamingClient(body, status: status)),
        );
        expect(describe(events.last), expected);
      });
    }

    test('업로드가 실패하면 워크플로우를 부르지 않아요', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        return http.Response('too large', 413);
      });
      final events = await run(
        service(client),
        ImagesInput([UploadFile(bytes: Uint8List(1), filename: 'a.png')]),
      );
      expect(events.map(describe), ['1', 'server:INTERNAL']);
      expect(calls, 1);
    });

    test('연결에 실패하면 network예요', () async {
      final client = MockClient(
        (_) async => throw http.ClientException('offline'),
      );
      final events = await run(service(client));
      expect(events.map(describe), ['network:INTERNAL']);
    });

    test('응답이 시작되지 않으면 timeout이에요', () async {
      final client = MockClient((_) => Completer<http.Response>().future);
      final events = await run(
        service(
          client,
          timeouts: const DifyTimeouts(response: Duration(milliseconds: 20)),
        ),
      );
      expect(events.map(describe), ['timeout:INTERNAL']);
    });

    test('스트리밍이 멈추면 timeout이에요', () async {
      final body = StreamController<List<int>>();
      addTearDown(body.close);
      final client = MockClient.streaming((_, _) async {
        body.add(utf8.encode(nodeStarted('[1] 입력 판별')));
        return http.StreamedResponse(body.stream, 200);
      });
      final events = await run(
        service(
          client,
          timeouts: const DifyTimeouts(idle: Duration(milliseconds: 20)),
        ),
      );
      expect(events.map(describe), ['1', 'timeout:INTERNAL']);
    });

    group('분석 멈추기', () {
      String started() => sse({
        'event': 'workflow_started',
        'task_id': 't-1',
        'data': <String, Object>{},
      });

      /// workflows/run에는 [first]를 보내고 [rest]가 끝날 때까지 기다려요.
      /// 멈추기 요청은 [stops]에 (주소, 본문)으로 모아요.
      http.Client stoppable(
        List<(String, Map<String, dynamic>)> stops,
        String first, {
        Stream<List<int>> rest = const Stream.empty(),
      }) {
        return MockClient.streaming((request, bodyStream) async {
          final body = await bodyStream.bytesToString();
          if (request.url.path.endsWith('/stop')) {
            expect(request.headers['Authorization'], 'Bearer test-key');
            stops.add((
              request.url.path,
              jsonDecode(body) as Map<String, dynamic>,
            ));
            return http.StreamedResponse(
              Stream.value(utf8.encode('{"result": "success"}')),
              200,
            );
          }
          return http.StreamedResponse(
            _thenRest(utf8.encode(first), rest),
            200,
          );
        });
      }

      test('결과 전에 시간이 넘으면 서버에도 멈추라고 해요', () async {
        final stops = <(String, Map<String, dynamic>)>[];
        final hang = StreamController<List<int>>();
        addTearDown(hang.close);
        final events = await run(
          service(
            stoppable(
              stops,
              started() + nodeStarted('[1] 입력 판별'),
              rest: hang.stream,
            ),
            timeouts: const DifyTimeouts(idle: Duration(milliseconds: 20)),
          ),
        );
        expect(events.map(describe), ['1', 'timeout:INTERNAL']);
        await pumpEventQueue();
        expect(stops, hasLength(1));
        expect(stops.single.$1, '/v1/workflows/tasks/t-1/stop');
        expect(stops.single.$2, {'user': 'device-test'});
      });

      test('결과를 받았으면 멈추지 않아요', () async {
        final stops = <(String, Map<String, dynamic>)>[];
        final events = await run(
          service(
            stoppable(
              stops,
              started() + finished(jsonEncode(readMock('result_ok.json'))),
            ),
          ),
        );
        expect(events.map(describe), ['done']);
        await pumpEventQueue();
        expect(stops, isEmpty);
      });

      test('서버가 실패를 알렸으면 멈추지 않아요', () async {
        final stops = <(String, Map<String, dynamic>)>[];
        final events = await run(
          service(
            stoppable(stops, started() + finished(null, status: 'failed')),
          ),
        );
        expect(events.map(describe), ['server:INTERNAL']);
        await pumpEventQueue();
        expect(stops, isEmpty);
      });

      test('실행이 시작되기 전(task_id 없음)이면 멈출 게 없어요', () async {
        final stops = <(String, Map<String, dynamic>)>[];
        final hang = StreamController<List<int>>();
        addTearDown(hang.close);
        await run(
          service(
            stoppable(stops, nodeStarted('[1] 입력 판별'), rest: hang.stream),
            timeouts: const DifyTimeouts(idle: Duration(milliseconds: 20)),
          ),
        );
        await pumpEventQueue();
        expect(stops, isEmpty);
      });

      test('멈추기 요청이 실패해도 조용히 넘어가요', () async {
        final hang = StreamController<List<int>>();
        addTearDown(hang.close);
        final client = MockClient.streaming((request, bodyStream) async {
          await bodyStream.drain<void>();
          if (request.url.path.endsWith('/stop')) {
            throw http.ClientException('offline');
          }
          return http.StreamedResponse(
            _thenRest(utf8.encode(started()), hang.stream),
            200,
          );
        });
        final events = await run(
          service(
            client,
            timeouts: const DifyTimeouts(idle: Duration(milliseconds: 20)),
          ),
        );
        expect(events.map(describe), ['timeout:INTERNAL']);
        await pumpEventQueue();
      });
    });

    test('빈 입력과 빠진 설정은 서버를 부르지 않아요', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('', 200);
      });
      expect(
        (await run(
          service(client),
          const PastedTextInput('  \n'),
        )).map(describe),
        ['result:EMPTY_INPUT'],
      );
      expect((await run(service(client, apiKey: ''))).map(describe), [
        'config:INTERNAL',
      ]);
      expect((await run(service(client, baseUrl: ''))).map(describe), [
        'config:INTERNAL',
      ]);
      expect(calls, 0);
    });
  });

  // 실제 HTTP 클라이언트로 확인해요 (스트리밍, 요청 끊기).
  group('로컬 서버', () {
    late HttpServer server;

    // 테스트 바인딩은 모든 HTTP 요청을 막으므로 여기서만 풀어요.
    HttpOverrides? blocked;
    setUp(() {
      blocked = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDown(() => HttpOverrides.global = blocked);

    Future<DifyAnalysisService> serve(
      Future<void> Function(HttpRequest) handler, {
      DifyTimeouts timeouts = const DifyTimeouts(),
    }) async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen(handler);
      return DifyAnalysisService(
        baseUrl: 'http://127.0.0.1:${server.port}/v1',
        apiKey: 'test-key',
        userId: () async => 'device-test',
        timeouts: timeouts,
      );
    }

    Future<void> openStream(HttpRequest request, String first) async {
      await request.drain<void>();
      request.response
        ..bufferOutput = false
        ..headers.contentType = ContentType('text', 'event-stream')
        ..add(utf8.encode(first));
      await request.response.flush();
    }

    test('응답이 끝나기 전에 단계가 도착해요', () async {
      final release = Completer<void>();
      final dify = await serve((request) async {
        await openStream(request, nodeStarted('[1] 입력 판별'));
        await release.future;
        request.response.add(
          utf8.encode(finished(jsonEncode(readMock('result_ok.json')))),
        );
        await request.response.close();
      });

      final events = <String>[];
      await for (final event in dify.analyze(const PastedTextInput('약관'))) {
        events.add(describe(event));
        // 첫 단계를 받은 뒤에야 서버가 나머지를 보내요.
        if (!release.isCompleted) release.complete();
      }
      expect(events, ['1', 'done']);
    });

    test('전체 시간이 넘으면 timeout으로 끊어요', () async {
      final dify = await serve(
        (request) => openStream(request, nodeStarted('[1] 입력 판별')),
        timeouts: const DifyTimeouts(total: Duration(milliseconds: 300)),
      );
      final events = await run(dify);
      expect(events.map(describe), ['1', 'timeout:INTERNAL']);
    });

    test('구독을 끊으면 연결도 끊어요', () async {
      final disconnected = Completer<void>();
      final dify = await serve((request) async {
        await openStream(request, nodeStarted('[1] 입력 판별'));
        // 연결이 살아 있는 동안 계속 써 보고, 실패하면 끊긴 거예요.
        unawaited(
          request.response.done
              .then((_) {}, onError: (Object _) {})
              .whenComplete(() {
                if (!disconnected.isCompleted) disconnected.complete();
              }),
        );
        while (!disconnected.isCompleted) {
          request.response.add(utf8.encode('event: ping\n\n'));
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });

      final first = Completer<void>();
      final subscription = dify.analyze(const PastedTextInput('약관')).listen((
        _,
      ) {
        if (!first.isCompleted) first.complete();
      });
      await first.future;
      await subscription.cancel();
      await disconnected.future.timeout(const Duration(seconds: 5));
    });

    test('화면을 나가면 서버에도 멈추라고 해요', () async {
      final stopped = Completer<(String, String)>();
      final dify = await serve((request) async {
        if (request.uri.path.endsWith('/stop')) {
          final body = await utf8.decoder.bind(request).join();
          if (!stopped.isCompleted) stopped.complete((request.uri.path, body));
          request.response.write('{"result": "success"}');
          await request.response.close();
          return;
        }
        await openStream(
          request,
          sse({
                'event': 'workflow_started',
                'task_id': 'task 1',
                'data': <String, Object>{},
              }) +
              nodeStarted('[1] 입력 판별'),
        );
        // 끊길 때까지 연결을 열어 둬요.
        await request.response.done.then((_) {}, onError: (Object _) {});
      });

      final first = Completer<void>();
      final subscription = dify.analyze(const PastedTextInput('약관')).listen((
        _,
      ) {
        if (!first.isCompleted) first.complete();
      });
      await first.future;
      await subscription.cancel();
      final (path, body) = await stopped.future.timeout(
        const Duration(seconds: 5),
      );
      expect(path, '/v1/workflows/tasks/task%201/stop');
      expect(jsonDecode(body), {'user': 'device-test'});
    });
  });

  test('user 값은 매번 다른 무작위 문자열이에요', () {
    final a = newDeviceUserId();
    expect(a, matches(RegExp(r'^device-[0-9a-f]{16}$')));
    expect(newDeviceUserId(), isNot(a));
  });
}
