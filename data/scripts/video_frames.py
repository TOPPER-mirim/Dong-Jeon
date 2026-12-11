"""스크롤 녹화 영상에서 '새 내용이 보이는 장면'만 골라 이미지로 저장한다 (T29 방법 B+).

영상을 Gemini에 통째로 보내지 않고, 앱이 장면을 골라 캡처 여러 장처럼 보낸다 (이유는 docs/video-input.md).
이 파일은 PC에서 녹화 샘플로 알고리즘을 시험하는 기준 구현이다. 앱(T30)은 같은 규칙을 Kotlin으로 옮긴다.

레포 루트에서:
  python data/scripts/video_frames.py 녹화.mp4                    # 장면만 골라 data/video_frames/<이름>/에 저장
  python data/scripts/video_frames.py 녹화.mp4 --analyze          # 고른 장면을 Dify에 images로 보내 끝까지 분석
  python data/scripts/video_frames.py 녹화.mp4 --every 1.0        # 비교용 방법 B (1초마다 무조건 1장)
  python data/scripts/video_frames.py 녹화.mp4 --dump-smalls 경로  # 앱(Dart)과 같은 장면을 고르는지 확인할 데이터
                                                                  # → DONGJEON_FRAMES_FIXTURE=경로 flutter test test/frame_select_test.dart
--analyze는 환경 변수 DIFY_API_KEY가 필요하다 (레포·명령 기록에 남기지 않기).
필요: pip install opencv-python-headless numpy

장면 고르는 규칙 (select_frames). 앱은 app/lib/floating/frame_select.dart (같은 규칙, 바꾸면 둘 다)
  1. 0.25초마다 후보 프레임을 꺼내 가로 192px 흑백으로 줄인다 (비교용. 저장은 원본 크기).
  2. 이웃 후보끼리 위아래로 밀어 보며 가장 잘 겹치는 스크롤 거리(dy)를 찾아 누적한다 (마지막 장면에서 얼마나 내려왔는지).
     위·아래 12%는 비교에서 뺀다 (상태 표시줄, 고정 제목, 하단 '동의하기' 버튼은 스크롤해도 그대로라서).
  3. 한 화면의 60%보다 많이 내려가기 직전 후보를 고른다 → 이어진 두 장의 본문이 겹쳐서 글이 빠지지 않고,
     겹친 줄은 Dify [1] 이미지 정리가 지운다.
  4. 밀어 봐도 안 겹치면(팝업, 다음 페이지) 화면이 바뀐 것으로 보고 새로 고른다.
     겹침 판단: 1 - 상관계수가 0.45 이하 (가로 192px 흑백. 실제 녹화로 정한 값, MATCH_ERR 주석).
  5. 고를 때는 0.25초 전부터 거의 안 움직인(멈춘) 후보를 먼저 고른다. 스크롤 중 프레임은 흐려서 Gemini가 글자를 잘못 읽는다.
  6. Dify는 한 번에 파일 10개까지라 10장을 넘으면 앞 10장만 쓴다(truncated). 한 번에 약 6.4화면 분량까지 된다.
"""
import argparse
import json
import mimetypes
import os
import sys
import time
import urllib.error
import urllib.request
import uuid

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT, "data", "video_frames")  # 커밋하지 않음 (.gitignore)

SAMPLE_SEC = 0.25     # 후보 간격
SMALL_W = 192         # 비교용 가로 크기 (96은 글자가 뭉개져 다른 글줄끼리도 맞아 보임)
BAND = (0.12, 0.88)   # 비교에 쓰는 세로 구간 (위·아래 고정 영역 제외)
MIN_OVERLAP = 0.1     # 밀어 볼 때 비교 구간에 남아야 하는 겹침 (화면 높이 대비) → 0.66화면까지 찾을 수 있음
MAX_ADVANCE = 0.6     # 이어진 두 장면 사이 최대 스크롤 (화면 높이 대비). 비교 구간(0.76) 안에서 0.16 이상 겹침
MIN_NEW = 0.08        # 마지막 장면이 이만큼은 새로워야 추가
STILL_DY = 0.02      # 앞 후보와 이만큼(화면 높이 대비) 이하로 움직였으면 멈춘 것
STILL_MIN = 0.2       # 멈춘 후보가 마지막 장면보다 이만큼(화면 높이 대비) 이상 내려갔으면 흐린 후보 대신 고름
MATCH_ERR = 0.45      # 1 - 상관계수가 이 아래면 '같은 내용을 민 것'. 2026-12-09 실제 녹화(ChatGPT 처리방침):
                      # 진짜 이웃 프레임 95%가 0.40 이하, 맞을 수 없는 쌍은 최소 0.51.
                      # 넘는 진짜 프레임은 '화면 바뀜'으로 처리돼 장면이 한 장 늘 뿐 글은 안 빠진다
MAX_FRAMES = 10       # Dify 클라우드 한 번 실행에 올릴 수 있는 파일 수


def to_small(gray):
    """비교용으로 줄인 float 배열 (가로 SMALL_W, 비율 유지)"""
    import cv2
    h, w = gray.shape[:2]
    sh = max(8, round(h * SMALL_W / w))
    return cv2.resize(gray, (SMALL_W, sh), interpolation=cv2.INTER_AREA).astype(np.float32)


def mismatch(pa, pb):
    """1 - 상관계수 (0 = 똑같음). 밝기·대비가 조금 달라도(스크롤 중 흐림, 압축) 무늬가 같으면 낮다.
    둘 다 거의 빈 화면이면 밝기 차로만 본다"""
    x = pa - pa.mean()
    y = pb - pb.mean()
    sx, sy = float((x * x).sum()), float((y * y).sum())
    n = x.size
    if sx < 4 * n or sy < 4 * n:  # 표준편차 2 미만: 무늬 없음
        return 0.0 if abs(float(pa.mean()) - float(pb.mean())) < 3 else 1.0
    return 1.0 - float((x * y).sum()) / (sx * sy) ** 0.5


def _search(a, b, dys):
    h = a.shape[0]
    top, bot = int(h * BAND[0]), int(h * BAND[1])
    out = []
    for dy in dys:
        if dy >= 0:
            pa, pb = a[top + dy:bot], b[top:bot - dy]
        else:
            pa, pb = a[top:bot + dy], b[top - dy:bot]
        out.append((mismatch(pa, pb), abs(dy), dy))
    return sorted(out)


def scroll_offset(a, b, coarse=True):
    """빠르게: 가로·세로 절반 크기에서 후보 거리 5개를 찾고, 원래 크기에서 그 근처(±3줄)만 다시 잰다"""
    h = a.shape[0]
    span = int(h * BAND[1]) - int(h * BAND[0])
    lim = span - max(4, int(h * MIN_OVERLAP))
    if not coarse or h < 64:
        return scroll_offset_full(a, b)
    a2, b2 = a[::2, ::2], b[::2, ::2]
    h2 = a2.shape[0]
    span2 = int(h2 * BAND[1]) - int(h2 * BAND[0])
    lim2 = span2 - max(4, int(h2 * MIN_OVERLAP))
    seeds = [d * 2 for _, _, d in _search(a2, b2, range(-lim2, lim2 + 1))[:5]]
    near = sorted({d for s in seeds for d in range(s - 3, s + 4) if -lim <= d <= lim})
    err, _, dy = _search(a, b, near)[0]
    return dy, err


def scroll_offset_full(a, b):
    """a(이전 장면) → b(후보)로 몇 줄 스크롤됐는지. (dy, err)
    dy > 0: 아래로 내려 새 내용이 보임, dy < 0: 위로 되돌아감. err는 겹친 부분의 mismatch (0~2)"""
    h = a.shape[0]
    top, bot = int(h * BAND[0]), int(h * BAND[1])
    span = bot - top
    min_rows = max(4, int(h * MIN_OVERLAP))
    best = (0, float("inf"))
    for dy in range(-(span - min_rows), span - min_rows + 1):
        if dy >= 0:
            pa, pb = a[top + dy:bot], b[top:bot - dy]
        else:
            pa, pb = a[top:bot + dy], b[top - dy:bot]
        err = mismatch(pa, pb)
        # 같은 오차면 덜 움직인 쪽 (빈 화면에서 아무 dy나 맞는 것 방지)
        if err < best[1] - 1e-6 or (abs(err - best[1]) <= 1e-6 and abs(dy) < abs(best[0])):
            best = (dy, err)
    return best


def is_scroll(a, b, err):
    """찾은 스크롤 거리로 밀었을 때 충분히 맞는지. 아니면 화면이 바뀐 것"""
    return err <= MATCH_ERR


def select_frames(smalls, max_advance=MAX_ADVANCE):
    """smalls: 후보 프레임(비교용) 목록. 고른 인덱스와 진단 정보를 돌려준다.
    이웃 후보끼리(0.25초 차이) 스크롤 거리를 재서 누적한다. 멀리 떨어진 두 장면을 바로 비교하면
    비슷한 글줄끼리 잘못 맞춰 글 빠짐을 놓칠 수 있어서다.
    고를 때는 멈춰 있던 후보(0.25초 전부터 거의 안 움직임)를 먼저 고른다. 스크롤 중 프레임은 흐리고 압축으로 뭉개져서
    Gemini가 글자를 잘못 읽는다 (2026-12-09 ChatGPT 녹화: '이 버전의' → '이 머신의')."""
    if not smalls:
        return [], {"gaps": 0, "changes": 0, "still": 0}
    n = len(smalls)
    h = smalls[0].shape[0]
    adv_limit = max_advance * h
    # 1) 이웃끼리 스크롤 거리 (None = 화면 바뀜)
    steps = [None]
    for i in range(1, n):
        dy, err = scroll_offset(smalls[i - 1], smalls[i])
        steps.append(dy if is_scroll(smalls[i - 1], smalls[i], err) else None)

    def still(i):
        """앞 후보(0.25초 전)부터 거의 안 움직임 → 화면이 멈춰 있어 선명함"""
        return i == 0 or (steps[i] is not None and abs(steps[i]) <= STILL_DY * h)

    # 2) 고르기
    kept = [0]
    kept_pos = pos = 0.0
    far = calm = None  # (인덱스, 위치): adv_limit 안쪽에서 가장 멀리 간 후보 / 그중 멈춰 있던 후보
    gaps = changes = 0

    def pick():
        """넘어가기 전에 남길 후보: 멈춘 후보가 충분히(STILL_MIN) 내려갔으면 그것, 아니면 가장 먼 후보"""
        if calm is not None and calm[1] - kept_pos >= STILL_MIN * h:
            return calm
        return far

    for i in range(1, n):
        if steps[i] is None:
            # 화면이 바뀜(팝업, 다음 단계) 또는 0.25초 사이에 화면 절반 넘게 넘김: 앞 구간 끝을 남기고 새로 시작
            changes += 1
            if far is not None and far[1] - kept_pos >= MIN_NEW * h:
                kept.append(far[0])
            kept.append(i)
            kept_pos = pos = 0.0
            far = calm = None
            continue
        pos += steps[i]
        if pos - kept_pos > adv_limit:
            p = pick()
            if p is not None:
                kept.append(p[0])
                kept_pos = p[1]
                # 고른 장면 뒤에 있던 후보만 남긴다
                far = far if far is not None and far[0] > p[0] and far[1] > kept_pos else None
                calm = calm if calm is not None and calm[0] > p[0] and calm[1] > kept_pos else None
            if pos - kept_pos > adv_limit:  # 한 번에 너무 많이 넘김: 사이 글이 빠졌을 수 있음
                gaps += 1
                kept.append(i)
                kept_pos = pos
                far = calm = None
                continue
        if pos > kept_pos:
            if far is None or pos >= far[1]:
                far = (i, pos)
            if still(i) and (calm is None or pos >= calm[1]):
                calm = (i, pos)
    last = calm if calm is not None and far is not None and far[1] - calm[1] < MIN_NEW * h else far
    if last is not None and last[1] - kept_pos >= MIN_NEW * h:
        kept.append(last[0])
    return kept, {"gaps": gaps, "changes": changes, "still": sum(1 for k in kept if still(k))}

def select_with_limit(smalls, limit=MAX_FRAMES):
    kept, info = select_frames(smalls)
    info["truncated"] = len(kept) > limit
    info["selected_before_limit"] = len(kept)
    return kept[:limit], info


def read_candidates(path, every):
    """(시각 초, 원본 BGR 프레임) 목록. every초마다 하나"""
    import cv2
    cap = cv2.VideoCapture(path)
    if not cap.isOpened():
        raise SystemExit(f"영상을 열 수 없어요: {path}")
    fps = cap.get(cv2.CAP_PROP_FPS) or 30
    step = max(1, round(fps * every))
    out, n = [], 0
    while True:
        ok, frame = cap.read()
        if not ok:
            break
        if n % step == 0:
            out.append((n / fps, frame))
        n += 1
    cap.release()
    return out


def upload(path, key, base):
    boundary = uuid.uuid4().hex
    mime = mimetypes.guess_type(path)[0] or "image/png"
    with open(path, "rb") as f:
        data = f.read()
    body = (f"--{boundary}\r\nContent-Disposition: form-data; name=\"user\"\r\n\r\nbatch-script\r\n"  # 실행(batch_analyze.run_dify)과 같은 user여야 함
            f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"{os.path.basename(path)}\"\r\n"
            f"Content-Type: {mime}\r\n\r\n").encode() + data + f"\r\n--{boundary}--\r\n".encode()
    req = urllib.request.Request(f"{base.rstrip('/')}/files/upload", data=body, method="POST", headers={
        "Authorization": f"Bearer {key}", "Content-Type": f"multipart/form-data; boundary={boundary}"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.loads(r.read())["id"]


def analyze(paths, app_name):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import batch_analyze as ba
    # 옮겨 적은 원문도 남긴다 (글 빠짐·중복 확인용)
    ba.DEBUG_NODES.update({"반복": "pages", "[1] 원문 확보 - 이미지 정리": "image_source", "[1] 원문 합치기": "source"})
    key = os.environ.get("DIFY_API_KEY", "")
    base = os.environ.get("DIFY_BASE", "https://api.dify.ai/v1")
    if not key:
        raise SystemExit("DIFY_API_KEY 환경 변수가 없어요 (레포에 저장하지 않기).")
    t0 = time.time()
    ids = [upload(p, key, base) for p in paths]
    files = [{"type": "image", "transfer_method": "local_file", "upload_file_id": i} for i in ids]
    debug = {}
    result, err = ba.analyze({"images": files, "app_name": app_name}, key, base, debug=debug)
    return result, err, time.time() - t0, debug


def main():
    p = argparse.ArgumentParser(description="스크롤 녹화에서 장면 고르기 (T29 B+)")
    p.add_argument("video")
    p.add_argument("--every", type=float, help="비교용: 장면 고르기 없이 N초마다 1장 (방법 B)")
    p.add_argument("--analyze", action="store_true", help="고른 장면을 Dify에 보내 분석")
    p.add_argument("--app-name", default="")
    p.add_argument("--dump-smalls", metavar="PATH",
                   help="비교용 후보(0~255 정수)를 PATH.bin, 고른 결과를 PATH.json으로 저장하고 끝내기 (앱 frame_select_test 용)")
    args = p.parse_args()

    import cv2
    if args.dump_smalls:
        cands = read_candidates(args.video, SAMPLE_SEC)
        # 앱은 0~255 정수로 비교하니, 같은 값으로 맞춰 고른다
        smalls = [np.round(to_small(cv2.cvtColor(fr, cv2.COLOR_BGR2GRAY))).clip(0, 255).astype(np.uint8)
                  for _, fr in cands]
        kept, info = select_with_limit([s.astype(np.float32) for s in smalls])
        with open(args.dump_smalls + ".bin", "wb") as f:
            for s in smalls:
                f.write(s.tobytes())
        h, w = smalls[0].shape
        with open(args.dump_smalls + ".json", "w", encoding="utf-8") as f:
            json.dump({"w": w, "h": h, "n": len(smalls), "kept": kept, **info}, f)
        print(f"후보 {len(smalls)}장 ({w}x{h}) → {kept} {info}")
        return
    name = os.path.splitext(os.path.basename(args.video))[0] + (f"_every{args.every:g}" if args.every else "")
    out = os.path.join(OUT_DIR, name)
    os.makedirs(out, exist_ok=True)
    for f in os.listdir(out):
        if f.endswith(".png"):
            os.remove(os.path.join(out, f))

    t0 = time.time()
    cands = read_candidates(args.video, args.every or SAMPLE_SEC)
    if args.every:
        kept, info = list(range(len(cands)))[:MAX_FRAMES], {"truncated": len(cands) > MAX_FRAMES,
                                                            "selected_before_limit": len(cands)}
    else:
        smalls = [to_small(cv2.cvtColor(fr, cv2.COLOR_BGR2GRAY)) for _, fr in cands]
        kept, info = select_with_limit(smalls)
    paths = []
    for k, idx in enumerate(kept):
        t, fr = cands[idx]
        path = os.path.join(out, f"{k + 1:02d}_{t:05.1f}s.png")
        cv2.imwrite(path, fr)
        paths.append(path)
    dur = cands[-1][0] if cands else 0
    h, w = cands[0][1].shape[:2] if cands else (0, 0)
    summary = {"video": os.path.basename(args.video), "duration_sec": round(dur, 1), "size": f"{w}x{h}",
               "candidates": len(cands), "kept": len(kept), "times": [round(cands[i][0], 2) for i in kept],
               "select_sec": round(time.time() - t0, 2), **info}
    print(json.dumps(summary, ensure_ascii=False, indent=1))
    if info.get("truncated"):
        print(f"! {MAX_FRAMES}장을 넘어서 앞부분만 저장했어요. 녹화를 나눠 주세요.")
    if info.get("gaps"):
        print(f"! 너무 빨리 넘긴 구간이 {info['gaps']}곳 있어요. 글이 빠졌을 수 있어요.")
    print(f"저장: {out}")

    if args.analyze:
        result, err, sec, debug = analyze(paths, args.app_name)
        summary["analyze_sec"] = round(sec, 1)
        summary["error"] = err
        with open(os.path.join(out, "result.json"), "w", encoding="utf-8", newline="\n") as f:
            json.dump({"summary": summary, "result": result, "debug": debug}, f, ensure_ascii=False, indent=1)
        if result is None:
            print(f"분석 실패: {err}")
        else:
            src = str((debug.get("source") or {}).get("source_text") or "")
            print(f"분석 {sec:.0f}초, status={result.get('status')}, overall={result.get('overall')}, "
                  f"옮겨 적은 원문 {len(src)}자 → {os.path.join(out, 'result.json')}")
    with open(os.path.join(out, "frames.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(summary, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
