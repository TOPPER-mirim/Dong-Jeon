import 'package:flutter/foundation.dart';

import 'floating_button.dart';
import 'frame_select.dart';

/// 녹화에서 고른 장면 (T30). 이미지는 메모리에만 있고 영상 파일은 이미 지웠어요.
class RecordedFrames {
  const RecordedFrames({
    required this.images,
    required this.selection,
    required this.candidateCount,
  });

  /// 고른 장면 PNG (최대 10장, 시간 순)
  final List<Uint8List> images;
  final FrameSelection selection;

  /// 0.25초마다 꺼낸 후보 수
  final int candidateCount;

  /// 10장을 넘어 앞부분만 검사하는지
  bool get truncated => selection.truncated;

  /// 너무 빨리 넘겨 글이 빠졌을 수 있는지
  bool get hasGaps => selection.gaps > 0;
}

typedef LoadRecording = Future<RecordedFrames?> Function(String path);

/// 녹화 → 후보 꺼내기(네이티브) → 장면 고르기(다른 isolate) → 고른 장면 PNG(네이티브, 영상 삭제).
/// 하나라도 실패하면 영상을 지우고 null.
Future<RecordedFrames?> loadRecordingFrames(
  String path, {
  FloatingButton? floating,
  Future<FrameSelection> Function(RecordCandidates job) select =
      _selectInIsolate,
}) async {
  final native = floating ?? FloatingButton.instance;
  try {
    final raw = await native.readRecordCandidates(
      path,
      everyMs: FrameSelect.sampleMs,
      width: FrameSelect.smallWidth,
    );
    final job = RecordCandidates.fromNative(raw);
    if (job == null || job.count == 0) {
      await native.deleteCapture(path);
      return null;
    }
    final selection = await select(job);
    final times = [for (final k in selection.kept) job.times[k]];
    final images = (await native.extractRecordFrames(
      path,
      times,
    ))?.whereType<Uint8List>().toList();
    if (images == null || images.length != times.length) {
      await native.deleteCapture(path);
      return null;
    }
    return RecordedFrames(
      images: List.unmodifiable(images),
      selection: selection,
      candidateCount: job.count,
    );
  } catch (_) {
    await native.deleteCapture(path);
    return null;
  }
}

/// 네이티브가 꺼낸 비교용 후보. 장면 고르기 isolate로 그대로 보낼 수 있어요.
class RecordCandidates {
  const RecordCandidates(this.times, this.width, this.height, this.pixels);

  final List<int> times;
  final int width;
  final int height;
  final Uint8List pixels;

  int get count => times.length;

  static RecordCandidates? fromNative(Map<Object?, Object?>? raw) {
    if (raw == null) return null;
    final times = raw['times'], w = raw['width'], h = raw['height'];
    final px = raw['pixels'];
    if (times is! List || w is! int || h is! int || px is! Uint8List) {
      return null;
    }
    if (w <= 0 || h <= 0 || px.length != times.length * w * h) return null;
    return RecordCandidates(times.cast<int>(), w, h, px);
  }

  List<SmallFrame> smalls() => [
    for (var i = 0; i < count; i++)
      SmallFrame(
        Uint8List.sublistView(
          pixels,
          i * width * height,
          (i + 1) * width * height,
        ),
        width,
        height,
      ),
  ];
}

FrameSelection _runSelect(RecordCandidates c) => selectFrames(c.smalls());

/// 60초 녹화면 후보 240장이라 몇 초 걸려요. 화면이 멈추지 않게 다른 isolate에서 해요.
Future<FrameSelection> _selectInIsolate(RecordCandidates job) =>
    compute(_runSelect, job);
