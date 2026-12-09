import 'dart:math' as math;
import 'dart:typed_data';

/// 스크롤 녹화에서 "새 내용이 보이는 장면"만 고르기 (T29 방법 B+, T30).
///
/// 기준 구현은 `data/scripts/video_frames.py`의 `select_frames`예요. 규칙·숫자를 바꾸면 둘 다 고쳐요.
/// 규칙 요약 (`docs/video-input.md`):
/// 1. 0.25초마다 꺼낸 후보를 가로 192px 흑백으로 줄여 비교해요 (네이티브가 줄여서 줘요).
/// 2. 이웃 후보끼리 위아래로 밀어 보며 스크롤 거리를 찾아 누적해요. 위·아래 12%는 비교에서 빼요.
/// 3. 한 화면의 60%보다 많이 내려가기 직전 후보를 골라요 (이어진 두 장이 겹쳐서 글이 빠지지 않게).
/// 4. 밀어 봐도 안 겹치면(1 - 상관계수 > 0.45) 화면이 바뀐 것으로 보고 새로 골라요.
/// 5. 멈춰 있던(선명한) 후보를 먼저 골라요.
/// 6. Dify는 한 번에 파일 10개까지라, 넘으면 앞 10장만 써요.
class FrameSelect {
  static const sampleMs = 250;
  static const smallWidth = 192;
  static const bandTop = 0.12;
  static const bandBottom = 0.88;
  static const minOverlap = 0.1;
  static const maxAdvance = 0.6;
  static const minNew = 0.08;
  static const stillDy = 0.02;
  static const stillMin = 0.2;
  static const matchErr = 0.45;
  static const maxFrames = 10;
}

/// 비교용으로 줄인 흑백 후보 한 장
class SmallFrame {
  SmallFrame(this.pixels, this.width, this.height)
    : assert(pixels.length == width * height);

  final Uint8List pixels;
  final int width;
  final int height;

  /// 가로·세로 한 칸씩 건너뛴 절반 크기 (빠른 1차 탐색용, Python `a[::2, ::2]`)
  SmallFrame half() {
    final w2 = (width + 1) ~/ 2, h2 = (height + 1) ~/ 2;
    final out = Uint8List(w2 * h2);
    for (var y = 0; y < h2; y++) {
      final src = y * 2 * width;
      for (var x = 0; x < w2; x++) {
        out[y * w2 + x] = pixels[src + x * 2];
      }
    }
    return SmallFrame(out, w2, h2);
  }
}

/// 고른 결과
class FrameSelection {
  const FrameSelection({
    required this.kept,
    required this.selectedBeforeLimit,
    required this.gaps,
    required this.changes,
    required this.still,
  });

  /// 고른 후보 번호 (최대 [FrameSelect.maxFrames]개)
  final List<int> kept;

  /// 10장 제한 전에 고른 수
  final int selectedBeforeLimit;

  /// 너무 빨리 넘겨 글이 빠졌을 수 있는 곳
  final int gaps;

  /// 화면이 바뀐 곳 (팝업, 다음 단계)
  final int changes;

  /// 고른 장면(10장 제한 전) 중 멈춰 있던 것
  final int still;

  /// 10장을 넘어 앞부분만 쓰는지
  bool get truncated => selectedBeforeLimit > kept.length;
}

/// 1 - 상관계수 (0 = 똑같음). a의 [aRow]행부터, b의 [bRow]행부터 [rows]행을 비교해요.
/// 둘 다 거의 무늬가 없으면 밝기 차로만 봐요.
double mismatch(SmallFrame a, int aRow, SmallFrame b, int bRow, int rows) {
  final w = a.width;
  final n = rows * w;
  if (n <= 0) return 1;
  final pa = a.pixels, pb = b.pixels;
  final oa = aRow * w, ob = bRow * w;
  var sa = 0.0, sb = 0.0, saa = 0.0, sbb = 0.0, sab = 0.0;
  for (var i = 0; i < n; i++) {
    final x = pa[oa + i].toDouble(), y = pb[ob + i].toDouble();
    sa += x;
    sb += y;
    saa += x * x;
    sbb += y * y;
    sab += x * y;
  }
  final ma = sa / n, mb = sb / n;
  final vx = saa - sa * ma, vy = sbb - sb * mb;
  if (vx < 4 * n || vy < 4 * n) {
    // 표준편차 2 미만: 무늬 없음
    return (ma - mb).abs() < 3 ? 0 : 1;
  }
  final cov = sab - sa * mb;
  return 1 - cov / math.sqrt(vx * vy);
}

/// (err, |dy|, dy) 오름차순: 오차가 같으면 덜 움직인 쪽
List<(double, int, int)> _search(
  SmallFrame a,
  SmallFrame b,
  Iterable<int> dys,
) {
  final h = a.height;
  final top = (h * FrameSelect.bandTop).toInt();
  final bot = (h * FrameSelect.bandBottom).toInt();
  final out = <(double, int, int)>[];
  for (final dy in dys) {
    final err = dy >= 0
        ? mismatch(a, top + dy, b, top, bot - top - dy)
        : mismatch(a, top, b, top - dy, bot - top + dy);
    out.add((err, dy.abs(), dy));
  }
  out.sort((x, y) {
    final c = x.$1.compareTo(y.$1);
    if (c != 0) return c;
    final d = x.$2.compareTo(y.$2);
    return d != 0 ? d : x.$3.compareTo(y.$3);
  });
  return out;
}

int _limit(int h) {
  final span =
      (h * FrameSelect.bandBottom).toInt() - (h * FrameSelect.bandTop).toInt();
  return span - math.max(4, (h * FrameSelect.minOverlap).toInt());
}

/// a(앞 후보) → b로 몇 줄 스크롤됐는지 (dy, err).
/// 절반 크기에서 후보 거리 5개를 찾고, 원래 크기에서 그 근처(±3줄)만 다시 재요.
(int, double) scrollOffset(SmallFrame a, SmallFrame b) {
  final h = a.height;
  final lim = _limit(h);
  if (h < 64) {
    final best = _search(a, b, [for (var d = -lim; d <= lim; d++) d]).first;
    return (best.$3, best.$1);
  }
  final a2 = a.half(), b2 = b.half();
  final lim2 = _limit(a2.height);
  final seeds = _search(a2, b2, [
    for (var d = -lim2; d <= lim2; d++) d,
  ]).take(5).map((s) => s.$3 * 2);
  final near = <int>{
    for (final s in seeds)
      for (var d = s - 3; d <= s + 3; d++)
        if (d >= -lim && d <= lim) d,
  }.toList()..sort();
  final best = _search(a, b, near).first;
  return (best.$3, best.$1);
}

/// 후보 목록에서 장면을 골라요. 결과는 같은 입력이면 `video_frames.py`와 같아요.
FrameSelection selectFrames(
  List<SmallFrame> smalls, {
  int limit = FrameSelect.maxFrames,
}) {
  if (smalls.isEmpty) {
    return const FrameSelection(
      kept: [],
      selectedBeforeLimit: 0,
      gaps: 0,
      changes: 0,
      still: 0,
    );
  }
  final n = smalls.length;
  final h = smalls.first.height;
  final advLimit = FrameSelect.maxAdvance * h;

  // 1) 이웃끼리 스크롤 거리 (null = 화면 바뀜)
  final steps = <int?>[null];
  for (var i = 1; i < n; i++) {
    final (dy, err) = scrollOffset(smalls[i - 1], smalls[i]);
    steps.add(err <= FrameSelect.matchErr ? dy : null);
  }
  bool still(int i) =>
      i == 0 ||
      (steps[i] != null && steps[i]!.abs() <= FrameSelect.stillDy * h);

  // 2) 고르기
  final kept = [0];
  var keptPos = 0.0, pos = 0.0;
  (int, double)? far, calm;
  var gaps = 0, changes = 0;

  for (var i = 1; i < n; i++) {
    final step = steps[i];
    if (step == null) {
      // 화면이 바뀜(팝업, 다음 단계) 또는 0.25초 사이에 화면 절반 넘게 넘김: 앞 구간 끝을 남기고 새로 시작
      changes++;
      final f = far;
      if (f != null && f.$2 - keptPos >= FrameSelect.minNew * h) kept.add(f.$1);
      kept.add(i);
      keptPos = pos = 0;
      far = calm = null;
      continue;
    }
    pos += step;
    if (pos - keptPos > advLimit) {
      // 넘어가기 전에 남길 후보: 멈춘 후보가 충분히 내려갔으면 그것, 아니면 가장 먼 후보
      final c = calm, f = far;
      final p = c != null && c.$2 - keptPos >= FrameSelect.stillMin * h ? c : f;
      if (p != null) {
        kept.add(p.$1);
        keptPos = p.$2;
        // 고른 장면 뒤에 있던 후보만 남겨요
        far = f != null && f.$1 > p.$1 && f.$2 > keptPos ? f : null;
        calm = c != null && c.$1 > p.$1 && c.$2 > keptPos ? c : null;
      }
      if (pos - keptPos > advLimit) {
        // 한 번에 너무 많이 넘김: 사이 글이 빠졌을 수 있어요
        gaps++;
        kept.add(i);
        keptPos = pos;
        far = calm = null;
        continue;
      }
    }
    if (pos > keptPos) {
      final f = far, c = calm;
      if (f == null || pos >= f.$2) far = (i, pos);
      if (still(i) && (c == null || pos >= c.$2)) calm = (i, pos);
    }
  }
  final f = far, c = calm;
  final last = c != null && f != null && f.$2 - c.$2 < FrameSelect.minNew * h
      ? c
      : f;
  if (last != null && last.$2 - keptPos >= FrameSelect.minNew * h) {
    kept.add(last.$1);
  }
  return FrameSelection(
    kept: List.unmodifiable(kept.take(limit)),
    selectedBeforeLimit: kept.length,
    gaps: gaps,
    changes: changes,
    still: kept.where(still).length,
  );
}
