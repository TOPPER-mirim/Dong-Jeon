"""사전 분석 결과를 앱에 넣을 catalog.json으로 만든다 (T14).

레포 루트에서:
  python data/scripts/export_catalog.py                       # data/catalog.json
  python data/scripts/export_catalog.py --copy-to app/assets/catalog.json   # 앱 assets에도 복사

입력: data/apps.csv (앱 이름·카테고리·아이콘·URL, status '완료'인 앱) + data/results/<app_id>.json (status ok인 결과)
- 결과의 app_name·category는 apps.csv 값으로 덮어쓴다 (LLM이 고른 카테고리보다 우선, T09 미룬 것)
- category_avg는 docs/compare-rules.md 1절 규칙 (못 찾은 항목은 평균에서 뺌, 소수 첫째 자리)
- docs/catalog.schema.json + 결과마다 docs/result.schema.json으로 검사하고 통과해야 저장
"""
import argparse
import csv
import json
import os
import shutil
import sys
from datetime import datetime, timedelta, timezone

import jsonschema

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
P = lambda *a: os.path.join(ROOT, *a)  # noqa: E731
CATEGORIES = ["sns", "shopping", "game", "study"]


def category_avg(entries):
    """entries = [(category, result)] → {category: {app_count, collected_item_count, third_party_count}}"""
    out = {}
    for cat in CATEGORIES:
        rs = [r for c, r in entries if c == cat]
        row = {"app_count": len(rs)}
        for key, field in (("collected_item_count", "collected_items"), ("third_party_count", "third_party")):
            vals = [r["metrics"][key] for r in rs if r["extracted"]["fields"][field]["found"]]
            row[key] = round(sum(vals) / len(vals) + 1e-9, 1) if vals else None
        out[cat] = row
    return out


def validators():
    cat = jsonschema.Draft202012Validator(json.load(open(P("docs", "catalog.schema.json"), encoding="utf-8")))
    rs = json.load(open(P("docs", "result.schema.json"), encoding="utf-8"))
    ok = jsonschema.Draft202012Validator({"$defs": rs["$defs"], "$ref": "#/$defs/ok"})
    return cat, ok


def problems(catalog):
    cat, ok = validators()
    probs = [f"catalog: {e.message}" for e in cat.iter_errors(catalog)]
    for a in catalog.get("apps", []):
        probs += [f"{a.get('app_id')} result: {e.message}" for e in ok.iter_errors(a.get("result", {}))]
    return probs


def build(apps, results, updated_at=None):
    """apps = apps.csv 행들, results = {app_id: 결과}. 완료 + ok인 앱만 넣는다"""
    rows, entries = [], []
    for a in apps:
        r = results.get(a["app_id"])
        # "기타"(etc) 앱도 넣는다 (둘러보기 "기타" 칩·링크 재사용, T50). 평균은 CATEGORIES 4개만 낸다
        if a.get("status") != "완료" or not r or r.get("status") != "ok" or a["category"] not in CATEGORIES + ["etc"]:
            continue
        r = dict(r, app_name=a["app_name"], category=a["category"])
        rows.append({"app_id": a["app_id"], "app_name": a["app_name"], "category": a["category"], "overall": r["overall"],
                     "analyzed_at": r["analyzed_at"], "icon": a.get("icon") or None,
                     "policy_url": a.get("policy_url") or None, "result": r})
        entries.append((a["category"], r))
    return {"schema_version": "1.0",
            "updated_at": updated_at or datetime.now(timezone(timedelta(hours=9))).strftime("%Y-%m-%d"),
            "category_avg": category_avg(entries), "apps": rows}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=P("data", "catalog.json"))
    ap.add_argument("--copy-to", help="앱 assets 경로 (예: app/assets/catalog.json)")
    a = ap.parse_args()
    with open(P("data", "apps.csv"), encoding="utf-8-sig", newline="") as f:
        apps = list(csv.DictReader(f))
    results = {}
    for x in apps:
        path = P("data", "results", f"{x['app_id']}.json")
        if os.path.exists(path):
            results[x["app_id"]] = json.load(open(path, encoding="utf-8"))
    catalog = build(apps, results)
    probs = problems(catalog)
    if probs:
        print("❌ 형식 검사 실패, 저장하지 않았어요:\n   - " + "\n   - ".join(probs[:20]))
        sys.exit(1)
    with open(a.out, "w", encoding="utf-8", newline="\n") as f:
        json.dump(catalog, f, ensure_ascii=False, indent=1)
    # 시트 category_avg 탭에 가져갈 CSV (docs/sheet-schema.md)
    with open(P("data", "category_avg.csv"), "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["category", "app_count", "collected_item_count", "third_party_count"])
        for c, v in catalog["category_avg"].items():
            w.writerow([c, v["app_count"], "" if v["collected_item_count"] is None else v["collected_item_count"],
                        "" if v["third_party_count"] is None else v["third_party_count"]])
    print(f"✅ {os.path.relpath(a.out, ROOT)}: 앱 {len(catalog['apps'])}개 ({os.path.getsize(a.out) // 1024}KB), data/category_avg.csv")
    for c, v in catalog["category_avg"].items():
        print(f"   {c:8} 앱 {v['app_count']:>2}개  수집 항목 평균 {v['collected_item_count']}  제3자 평균 {v['third_party_count']}")
    short = [c for c, v in catalog["category_avg"].items() if v["app_count"] < 5]
    if short:
        print(f"   ⚠️ 5개 미만 카테고리: {', '.join(short)} (T10 목표 카테고리마다 5개 이상, 3개 미만이면 비교 탭이 비교하지 않음)")
    if a.copy_to:
        shutil.copyfile(a.out, P(a.copy_to))
        print(f"   복사: {a.copy_to}")


if __name__ == "__main__":
    main()
