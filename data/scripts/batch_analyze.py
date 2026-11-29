"""앱 목록(data/apps.csv)을 Dify 워크플로우로 일괄 분석한다 (T12. Zapier를 쓰지 않는 이유는 docs/batch-analyze.md).

레포 루트에서 (키는 환경 변수로만, 레포·명령 기록에 남기지 않기):
  PowerShell: $env:DIFY_API_KEY = "app-..."      Git Bash: export DIFY_API_KEY=app-...
  python data/scripts/batch_analyze.py --dry-run        # Dify는 부르지 않고 무엇을 보낼지만 확인
  python data/scripts/batch_analyze.py --limit 5        # 상태가 '대기'인 앱 5개
  python data/scripts/batch_analyze.py --only kakaotalk coupang
  python data/scripts/batch_analyze.py --retry-failed   # '실패'도 다시

하는 일 (앱 하나마다)
  1. 원문 준비: fetch=local → 이 컴퓨터에서 열어 text로 / dify → url을 그대로 / file → data/policies/<app_id>.txt
     local인데 이 컴퓨터에서 막혀 있으면(127.0.0.1) 자동으로 dify 방식으로 보낸다.
  2. Dify 실행 (streaming: 오래 걸려도 연결이 덜 끊김) → workflow_finished의 outputs.result
  3. data/results/<app_id>.json 저장, data/results.csv 다시 만들기, data/apps.csv의 status·note 갱신
필요: 표준 라이브러리만. 환경 변수 DIFY_API_KEY (필수), DIFY_BASE (기본 https://api.dify.ai/v1)
"""
import argparse
import csv
import glob
import json
import os
import sys
import time
import urllib.error
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import policy_fetch as pf  # noqa: E402

ROOT = pf.ROOT
APPS = os.path.join(ROOT, "data", "apps.csv")
RESULTS_DIR = os.path.join(ROOT, "data", "results")
# 진단용 중간 결과 (커밋하지 않음, .gitignore). 정확도 평가(T16)에서 틀린 원인을 볼 때 쓴다
DEBUG_DIR = os.path.join(ROOT, "data", "results_debug")
# 이 노드들의 출력을 저장한다: AI 원본 추출(검증 전), 추출 정리, 근거 검증 보고서
DEBUG_NODES = {"[2] 항목 추출": "llm_text", "[2] 항목 추출 - 재시도": "llm_text_retry",
               "[2] 추출 정리": "extracted_before_verify", "[2] 추출 정리 - 재시도": "extracted_before_verify_retry",
               "[3] 근거 검증": "verify"}
RESULTS_CSV = os.path.join(ROOT, "data", "results.csv")
POLICIES = os.path.join(ROOT, "data", "policies")
SOURCES = os.path.join(ROOT, "data", "sources")  # local로 연 원문 (file은 data/policies 그대로)
RESULT_COLUMNS = ["app_id", "analyzed_at", "status", "overall", "collected_item_count", "third_party_count",
                  "collected_found", "third_party_found", "error_code", "result_file"]


def read_apps():
    with open(APPS, encoding="utf-8-sig", newline="") as f:
        r = csv.DictReader(f)
        return r.fieldnames, list(r)


def write_apps(fields, apps):
    with open(APPS, "w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fields, lineterminator="\n")
        w.writeheader()
        w.writerows(apps)


def save_source(app_id, text):
    """Dify에 보낸 원문을 data/sources/<app_id>.txt로 남긴다 (정답 작성·근거 확인용, T11)"""
    os.makedirs(SOURCES, exist_ok=True)
    with open(os.path.join(SOURCES, f"{app_id}.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def prepare(app):
    """(inputs dict, 설명) 또는 (None, 실패 이유)"""
    name = app["app_name"]
    mode = app["fetch"] or "local"
    if mode == "file":
        path = os.path.join(POLICIES, f"{app['app_id']}.txt")
        if not os.path.exists(path):
            return None, f"data/policies/{app['app_id']}.txt 없음"
        return {"text": open(path, encoding="utf-8").read(), "app_name": name}, "파일 본문"
    if mode == "local":
        text, info = pf.fetch(app["policy_url"])
        if info["ok"]:
            save_source(app["app_id"], text)
            return {"text": text, "app_name": name}, f"이 컴퓨터에서 연 본문 {info['chars']}자"
        if not info.get("blocked"):
            return None, f"페이지 열기 실패: {info['why']}"
        mode = "dify"  # 이 컴퓨터에서 막힌 주소 → Dify가 열게
    if not app["policy_url"]:
        return None, "URL 없음"
    return {"url": app["policy_url"], "app_name": name}, "Dify가 URL을 직접 엶"


def run_dify(inputs, key, base, timeout=600, debug=None):
    """streaming으로 실행하고 workflow_finished의 (status, result 문자열, error)를 돌려준다.
    status가 partial-succeeded여도 result가 있으면 정상이다: 오류 처리를 '기본값'으로 둔 노드(URL 가져오기, 요약 LLM)가
    실패해도 워크플로우는 계약 형식 결과(FETCH_FAILED 에러나 기본 문장 결과)를 낸다. 실패한 노드는 error에 적는다."""
    body = json.dumps({"inputs": inputs, "response_mode": "streaming", "user": "batch-script"}).encode("utf-8")
    req = urllib.request.Request(f"{base.rstrip('/')}/workflows/run", data=body, method="POST",
                                 headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"})
    failed_nodes = []
    with urllib.request.urlopen(req, timeout=timeout) as r:
        for raw in r:
            line = raw.decode("utf-8", "replace").strip()
            if not line.startswith("data:"):
                continue
            try:
                ev = json.loads(line[5:].strip())
            except ValueError:
                continue
            if ev.get("event") == "node_finished":
                d = ev.get("data") or {}
                if d.get("status") in ("failed", "exception"):
                    failed_nodes.append(f"{d.get('title')}: {str(d.get('error'))[:120]}")
                if debug is not None and d.get("title") in DEBUG_NODES:
                    debug[DEBUG_NODES[d["title"]]] = d.get("outputs")
                if debug is not None:
                    debug["failed_nodes"] = failed_nodes
            if ev.get("event") == "workflow_finished":
                d = ev.get("data") or {}
                err = d.get("error") or ("; ".join(failed_nodes) if failed_nodes else None)
                return d.get("status"), (d.get("outputs") or {}).get("result"), err
            if ev.get("event") == "error":
                return "failed", None, ev.get("message")
    return "failed", None, "workflow_finished 이벤트를 받지 못함"


def analyze(inputs, key, base, tries=3, debug=None):
    for i in range(tries):
        try:
            if debug is not None:
                debug.clear()
            status, result, err = run_dify(inputs, key, base, debug=debug)
        except urllib.error.HTTPError as e:
            msg = e.read().decode("utf-8", "replace")[:200]
            if e.code in (429, 500, 502, 503, 504) and i < tries - 1:
                time.sleep(30 * (i + 1))
                continue
            return None, f"HTTP {e.code}: {msg}"
        except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
            if i < tries - 1:
                time.sleep(10 * (i + 1))
                continue
            return None, f"연결 실패: {e}"
        if status not in ("succeeded", "partial-succeeded") or not result:
            return None, f"Dify 실행 실패 ({status}): {err}"
        return (json.loads(result) if isinstance(result, str) else result), (err if status == "partial-succeeded" else None)
    return None, "재시도 초과"


def save_debug(app_id, debug):
    """[2] AI 원본 추출·[3] 근거 검증 보고서를 data/results_debug/<app_id>.json으로 (진단용)"""
    if not debug:
        return
    os.makedirs(DEBUG_DIR, exist_ok=True)
    out = {}
    for k, v in debug.items():
        # 문자열로 온 JSON은 풀어서 보기 좋게
        if isinstance(v, dict):
            v = {kk: _maybe_json(vv) for kk, vv in v.items()}
        out[k] = v
    with open(os.path.join(DEBUG_DIR, f"{app_id}.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)


def _maybe_json(v):
    if isinstance(v, str) and v[:1] in "{[":
        try:
            return json.loads(v)
        except ValueError:
            return v
    return v


def rebuild_results_csv():
    rows = []
    for path in sorted(glob.glob(os.path.join(RESULTS_DIR, "*.json"))):
        r = json.load(open(path, encoding="utf-8"))
        app_id = os.path.splitext(os.path.basename(path))[0]
        row = {"app_id": app_id, "status": r.get("status"), "result_file": f"data/results/{app_id}.json"}
        if r.get("status") == "ok":
            f = r["extracted"]["fields"]
            row.update(analyzed_at=r["analyzed_at"], overall=r["overall"],
                       collected_item_count=r["metrics"]["collected_item_count"],
                       third_party_count=r["metrics"]["third_party_count"],
                       collected_found=str(bool(f["collected_items"]["found"])).lower(),
                       third_party_found=str(bool(f["third_party"]["found"])).lower())
        else:
            row.update(error_code=(r.get("error") or {}).get("code"), analyzed_at=r.get("analyzed_at", ""))
        rows.append(row)
    with open(RESULTS_CSV, "w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=RESULT_COLUMNS, lineterminator="\n")
        w.writeheader()
        w.writerows(rows)
    return rows


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--only", nargs="*", help="이 app_id만 (상태와 상관없이)")
    ap.add_argument("--limit", type=int, default=0, help="최대 몇 개")
    ap.add_argument("--retry-failed", action="store_true", help="'실패' 상태도 다시 분석")
    ap.add_argument("--dry-run", action="store_true", help="Dify를 부르지 않고 보낼 입력만 확인")
    ap.add_argument("--sleep", type=float, default=5, help="앱 사이 쉬는 시간(초). Gemini 무료 한도 대비")
    a = ap.parse_args()

    key = os.environ.get("DIFY_API_KEY", "")
    base = os.environ.get("DIFY_BASE", "https://api.dify.ai/v1")
    if not key and not a.dry_run:
        print("DIFY_API_KEY 환경 변수가 없어요. Dify 앱 → API 접근에서 키를 만들어 환경 변수로 넣어 주세요 (레포에 저장하지 않기).")
        sys.exit(2)

    fields, apps = read_apps()
    if a.only:
        todo = [x for x in apps if x["app_id"] in a.only]
    else:
        want = {"대기", "실패"} if a.retry_failed else {"대기"}
        todo = [x for x in apps if x["status"] in want]
    if a.limit:
        todo = todo[:a.limit]
    print(f"분석할 앱 {len(todo)}개" + (" (dry-run)" if a.dry_run else ""))
    os.makedirs(RESULTS_DIR, exist_ok=True)

    done = failed = 0
    for i, app in enumerate(todo, 1):
        head = f"[{i}/{len(todo)}] {app['app_id']} ({app['app_name']})"
        inputs, how = prepare(app)
        if inputs is None:
            print(f"❌ {head}: {how}")
            app["status"], app["note"] = "실패", how
            failed += 1
            write_apps(fields, apps)
            continue
        if a.dry_run:
            print(f"   {head}: {how} → inputs {sorted(inputs)}")
            continue
        app["status"] = "분석중"
        write_apps(fields, apps)
        t0 = time.time()
        debug = {}
        result, err = analyze(inputs, key, base, debug=debug)
        save_debug(app["app_id"], debug)
        took = time.time() - t0
        if result is not None and err:
            print(f"   ℹ️ {app['app_id']}: 일부 노드 실패를 기본값으로 처리함 — {err[:150]}")
        if result is None:
            print(f"❌ {head}: {err} ({took:.0f}초)")
            app["status"], app["note"] = "실패", err[:200]
            failed += 1
        else:
            json.dump(result, open(os.path.join(RESULTS_DIR, f"{app['app_id']}.json"), "w", encoding="utf-8",
                                   newline="\n"), ensure_ascii=False, indent=1)
            if result.get("status") == "ok":
                print(f"✅ {head}: 종합 {result['overall']}, 카드 {result['shown_count']}개 ({how}, {took:.0f}초)")
                app["status"] = "완료"  # 메모(note)는 사람이 쓴 것이라 그대로 둔다
                done += 1
            else:
                e = result.get("error") or {}
                print(f"❌ {head}: {e.get('code')} {e.get('message')} ({how}, {took:.0f}초)")
                app["status"], app["note"] = "실패", f"{e.get('code')}: {how}"
                failed += 1
        write_apps(fields, apps)
        if i < len(todo):
            time.sleep(a.sleep)

    if not a.dry_run:
        rows = rebuild_results_csv()
        print(f"\n완료 {done}, 실패 {failed}. data/results.csv {len(rows)}행 → 시트 results 탭에 가져오기")
        print("다음: python data/scripts/export_catalog.py")


if __name__ == "__main__":
    main()
