import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dongjeon/floating/frame_select.dart';
import 'package:flutter_test/flutter_test.dart';

const _w = FrameSelect.smallWidth;
const _h = 416; // 720×1560 녹화를 가로 192로 줄인 크기
const _header = 46, _footer = 56; // 고정 제목, 하단 '동의하기' 버튼

/// 약관처럼 줄마다 길이가 다른 글줄이 이어진 긴 페이지 (흰 바탕, 검은 글)
Uint8List _page(int rows, {int seed = 0}) {
  final rnd = Random(seed);
  final page = Uint8List(rows * _w)..fillRange(0, rows * _w, 255);
  for (var top = 4; top + 4 < rows; top += 7) {
    var x = 6;
    final end = 40 + rnd.nextInt(_w - 46);
    while (x < end) {
      final word = 4 + rnd.nextInt(14);
      for (var y = top; y < top + 4; y++) {
        for (var i = x; i < min(x + word, end); i++) {
          // 글자 획처럼 얼룩지게
          if (rnd.nextInt(3) > 0) page[y * _w + i] = 30;
        }
      }
      x += word + 3;
    }
  }
  return page;
}

/// 페이지를 [offset]줄 내린 화면. 위·아래는 고정 영역
SmallFrame _view(Uint8List page, int offset, {int fixedShade = 200}) {
  final px = Uint8List(_w * _h);
  for (var y = 0; y < _h; y++) {
    if (y < _header || y >= _h - _footer) {
      for (var x = 0; x < _w; x++) {
        px[y * _w + x] = (x ~/ 12).isEven ? fixedShade : fixedShade - 60;
      }
    } else {
      final src = (offset + y - _header) * _w;
      px.setRange(y * _w, (y + 1) * _w, page, src);
    }
  }
  return SmallFrame(px, _w, _h);
}

/// 0.25초마다의 스크롤 위치 → 후보 목록
List<SmallFrame> _record(Uint8List page, List<int> offsets) => [
  for (final o in offsets) _view(page, o),
];

/// 멈췄다가 [step]줄씩 [moves]번 내리고 다시 멈추기를 반복
List<int> _scrollPattern({
  required int stops,
  required int moves,
  required int step,
  int hold = 2,
}) {
  final out = <int>[];
  var pos = 0;
  for (var s = 0; s < stops; s++) {
    for (var i = 0; i < hold; i++) {
      out.add(pos);
    }
    for (var i = 0; i < moves; i++) {
      pos += step;
      out.add(pos);
    }
  }
  for (var i = 0; i < hold; i++) {
    out.add(pos);
  }
  return out;
}

void main() {
  final page = _page(3000);

  test('이웃 화면의 스크롤 거리를 찾아요', () {
    for (final dy in [0, 5, 37, 120, -30]) {
      final a = _view(page, 500), b = _view(page, 500 + dy);
      final (found, err) = scrollOffset(a, b);
      expect(found, dy, reason: 'dy=$dy');
      expect(err, lessThan(0.05));
    }
  });

  test('전혀 다른 화면은 겹치지 않아요 (화면 바뀜)', () {
    final other = _page(1000, seed: 9);
    final (_, err) = scrollOffset(_view(page, 0), _view(other, 0));
    expect(err, greaterThan(FrameSelect.matchErr));
  });

  test('멈춘 화면만 있으면 한 장', () {
    final sel = selectFrames(_record(page, List.filled(12, 0)));
    expect(sel.kept, [0]);
    expect(sel.truncated, isFalse);
  });

  test('천천히 스크롤하면 이어진 장면끼리 겹치고(글 빠짐 없음) 멈춘 장면을 골라요', () {
    final offsets = _scrollPattern(stops: 5, moves: 4, step: 40);
    final sel = selectFrames(_record(page, offsets));
    final view = _h - _header - _footer;
    expect(sel.gaps, 0);
    expect(sel.changes, 0);
    for (var i = 1; i < sel.kept.length; i++) {
      final advance = offsets[sel.kept[i]] - offsets[sel.kept[i - 1]];
      expect(advance, greaterThan(0));
      // 비교 구간 안에서 겹쳐야 다음 장면과 글이 이어져요
      expect(advance, lessThanOrEqualTo(FrameSelect.maxAdvance * _h));
      expect(advance, lessThan(view));
    }
    // 마지막 화면까지 담아요
    expect(offsets[sel.kept.last], offsets.last);
    expect(sel.still, greaterThanOrEqualTo(sel.kept.length - 1));
  });

  test('팝업처럼 화면이 바뀌면 새 장면으로 골라요', () {
    final other = _page(1000, seed: 3);
    final frames = [
      ..._record(page, [0, 0, 30, 60, 60]),
      _view(other, 0),
      _view(other, 0),
    ];
    final sel = selectFrames(frames);
    expect(sel.changes, 1);
    expect(sel.kept, contains(5));
    expect(sel.kept, contains(4)); // 바뀌기 전 마지막 화면
  });

  test('0.25초 사이에 화면 60%보다 많이 넘기면 빈틈으로 세요', () {
    // 260줄: 겹침은 찾을 수 있지만(비교 구간 안) 한 장면에서 넘어갈 수 있는 거리(0.6화면)보다 멀어요
    final sel = selectFrames(_record(page, [0, 0, 260, 520, 520]));
    expect(sel.gaps, greaterThan(0));
    expect(sel.kept, containsAll([0, 2, 3]));
  });

  test('겹치는 부분이 없을 만큼 넘기면 화면 바뀜으로 보고 이어서 골라요', () {
    final sel = selectFrames(_record(page, [0, 0, 330, 330]));
    expect(sel.changes, 1);
    expect(sel.kept, [0, 2]);
  });

  test('10장을 넘으면 앞 10장만 쓰고 표시해요', () {
    final offsets = _scrollPattern(stops: 16, moves: 4, step: 40);
    final sel = selectFrames(_record(_page(8000, seed: 1), offsets));
    expect(sel.kept, hasLength(FrameSelect.maxFrames));
    expect(sel.selectedBeforeLimit, greaterThan(FrameSelect.maxFrames));
    expect(sel.truncated, isTrue);
  });

  // 실제 녹화로 Python 기준 구현(video_frames.py)과 같은 장면을 고르는지 (파일이 있을 때만).
  // 만들기: python data/scripts/video_frames.py 녹화.mp4 --dump-smalls <경로> → <경로>.bin, <경로>.json
  final fixture = Platform.environment['DONGJEON_FRAMES_FIXTURE'];
  test(
    '실제 녹화: Python과 같은 장면',
    () {
      final meta =
          jsonDecode(File('$fixture.json').readAsStringSync())
              as Map<String, dynamic>;
      final w = meta['w'] as int, h = meta['h'] as int, n = meta['n'] as int;
      final bytes = File('$fixture.bin').readAsBytesSync();
      final smalls = [
        for (var i = 0; i < n; i++)
          SmallFrame(
            Uint8List.sublistView(bytes, i * w * h, (i + 1) * w * h),
            w,
            h,
          ),
      ];
      final sw = Stopwatch()..start();
      final sel = selectFrames(smalls);
      // ignore: avoid_print
      print('후보 $n장 → ${sel.kept} (${sw.elapsedMilliseconds}ms)');
      expect(sel.kept, meta['kept']);
      expect(sel.selectedBeforeLimit, meta['selected_before_limit']);
      expect(sel.gaps, meta['gaps']);
      expect(sel.changes, meta['changes']);
      expect(sel.still, meta['still']);
    },
    skip: fixture == null ? 'DONGJEON_FRAMES_FIXTURE 없음' : false,
  );
}
