import 'dart:convert';

import 'package:flutter/services.dart';

import '../data/mock_assets.dart';
import 'analysis_service.dart';
import 'dify_stream.dart';

/// 목업 모드에서 돌려줄 결과. 이름은 `--dart-define=MOCK_RESULT=` 값이에요.
enum MockScenario {
  ok(MockAssets.resultOk),
  unknown(MockAssets.resultUnknown),
  error(MockAssets.resultError);

  const MockScenario(this.asset);

  final String asset;
}

/// 실제 호출 없이 `stream_events.txt`의 단계를 시간차로 보내고 목업 결과를 돌려줘요.
///
/// 입력 내용과 상관없이 항상 [scenario]의 결과가 나와요.
class MockAnalysisService implements AnalysisService {
  MockAnalysisService({
    this.scenario = MockScenario.ok,
    this.stepDelay = const Duration(milliseconds: 1200),
    this.bundle,
  });

  final MockScenario scenario;

  /// 단계 하나가 걸리는 시간
  final Duration stepDelay;

  final AssetBundle? bundle;

  @override
  Stream<AnalysisEvent> analyze(AnalysisInput input) async* {
    final assets = bundle ?? rootBundle;
    final events = await assets.loadString(MockAssets.streamEvents);
    final result = await assets.loadString(scenario.asset);

    final decoder = SseDecoder();
    final interpreter = DifyEventInterpreter();
    for (final line in const LineSplitter().convert(events)) {
      final json = decoder.addLine(line);
      // 예시 파일의 마지막 이벤트에는 진짜 결과가 없어서 아래에서 따로 보내요.
      if (json == null || json['event'] == 'workflow_finished') continue;
      final event = interpreter.interpret(json);
      if (event is! AnalysisProgress) continue;
      yield event;
      await Future<void>.delayed(stepDelay);
      // 에러는 첫 단계에서 끝나요.
      if (scenario == MockScenario.error) break;
    }
    yield DifyEventInterpreter.parseResult(result);
  }
}
