"""AI 추출 정확도 평가 (T15). 정답(data/golden.csv) vs AI 결과(data/results/<app_id>.json의 extracted).

레포 루트에서:
  python data/scripts/evaluate.py                      # 항목별 일치율 + 틀린 사례, data/eval/에 회차 저장
  python data/scripts/evaluate.py --note "terms.md에 국외 이전 반례 추가"   # 회차 기록에 바뀐 점 적기
  python data/scripts/evaluate.py --no-save            # 저장하지 않고 보기만
  python data/scripts/evaluate.py --agreement          # (T11) 같은 앱을 두 사람이 채운 줄끼리 비교
  python data/scripts/evaluate.py --template           # golden.csv에 '완료' 앱의 빈 줄 추가 (이미 있는 줄은 그대로)

비교 방법 (docs/eval.md)
- 항목마다 판정에 쓰이는 사실 1~3개(found, value, value2)를 정답과 AI에서 같은 방식으로 뽑아 비교한다 → "사실 일치율"
- 정답 사실로 판정 코드(dify/nodes/n3_judge.py)를 그대로 돌려 나온 신호등과 AI 신호등을 비교한다 → "신호등 일치율"
- count(수집 항목 수 등)는 일치율에 넣지 않고 따로 본다 (정답의 20%(내림)와 1 중 큰 값 이내면 맞음)
"""
import argparse
import csv
import glob
import importlib.util
import json
import os
import subprocess
import sys
from datetime import datetime, timedelta, timezone

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
P = lambda *a: os.path.join(ROOT, *a)  # noqa: E731
_s = importlib.util.spec_from_file_location("n3_judge", P("dify", "nodes", "n3_judge.py"))
J = importlib.util.module_from_spec(_s)
_s.loader.exec_module(J)

GOLDEN = P("data", "golden.csv")
COLUMNS = ["app_id", "author", "field", "found", "value", "value2", "count", "evidence", "article", "memo"]
YN, YNU, LIST3 = ["Y", "N"], ["Y", "N", "모름"], ["목록", "목록없음", "없음"]
FIELDS = J.FIELD_ORDER
LABEL = J.FIELD_LABEL
TARGET = 0.85

# 항목마다 value·value2·count가 뜻하는 것 (docs/golden-guide.md 표와 같아야 함)
FACTS = {
    "collected_items": {"value": ("필수 항목에 민감정보(주민번호·건강 등, 본인확인기관 처리는 제외)", YN), "value2": ("필수 항목에 위치정보", YN),
                        "count": "수집 항목 수"},
    "purposes": {"value": ("꼭 동의해야 하는 목적에 광고·마케팅", YN)},
    "retention": {"value": ("탈퇴 후에도 보관하는 정보가 있음", YN),
                  "value2": ("그중 법 근거가 없거나 법정 기간보다 김", YN)},
    "third_party": {"value": ("다른 회사에 제공함", YN), "value2": ("광고·마케팅 목적으로 제공", YN), "count": "받는 곳 수"},
    "outsourcing": {"value": ("위탁 업체", LIST3), "count": "업체 수"},
    "overseas_transfer": {"value": ("해외로 옮김", LIST3), "value2": ("연락처·위치정보를 해외로", YN)},
    "ads_marketing": {"value": ("맞춤형 광고나 광고 메시지를 함", YN), "value2": ("그게 필수 동의", YN)},
    "location": {"value": ("위치정보를 수집함", YN), "value2": ("위치정보가 필수", YNU)},
    "children_under_14": {"value": ("만 14세 미만 가입을 받음", YNU), "value2": ("보호자(법정대리인) 동의를 받음", YNU)},
    "withdrawal": {"value": ("앱·웹에서 바로 철회할 수 있음", YN)},
}


def _yn(b):
    return "Y" if b else "N"


def _ynu(v):
    return "Y" if v is True else ("N" if v is False else "모름")


# ---------- AI 추출 결과 → 사실 ----------
def facts_from_field(name, f):
    """AI(또는 손으로 채운 추출 JSON)의 항목 하나 → {found, value, value2, count}"""
    f = f if isinstance(f, dict) else {}
    out = {"found": _yn(f.get("found"))}
    if not f.get("found"):
        return out
    rule = J.judge_field(name, f)[0]
    lst = lambda k: J._list(f.get(k))  # noqa: E731
    if name == "collected_items":
        req = [i for i in lst("items") if i.get("required") is True]
        # 본인확인기관이 처리하는 주민등록번호(R-CI-91)는 위험이 아니라 빼고 센다 (법률 검토 2026-12-11)
        out.update(value=_yn(rule in ("R-CI-01", "R-CI-03")),
                   value2=_yn(any(i.get("data_type") == "location" for i in req)), count=len(lst("items")))
    elif name == "purposes":
        out["value"] = _yn(any(i.get("purpose_type") in ("marketing", "ads") and i.get("required") is True
                               for i in lst("items")))
    elif name == "retention":
        out.update(value=_yn(any(i.get("after_withdrawal") for i in lst("items"))), value2=_yn(rule == "R-RE-02"))
    elif name == "third_party":
        rec = lst("recipients")
        out.update(value=_yn(bool(rec) or f.get("provides") is True),
                   value2=_yn(any(r.get("purpose_type") in ("ads", "marketing") for r in rec)),
                   count=sum(J._count(r) for r in rec))
    elif name == "outsourcing":
        out.update(value={"R-OS-01": "목록", "R-OS-02": "목록없음"}.get(rule, "없음"), count=len(lst("contractors")))
    elif name == "overseas_transfer":
        out.update(value={"R-OT-01": "목록", "R-OT-02": "목록", "R-OT-03": "목록없음"}.get(rule, "없음"),
                   value2=_yn(rule == "R-OT-01"))
    elif name == "ads_marketing":
        parts = [J._dict(f.get("personalized_ads")), J._dict(f.get("marketing_messages"))]
        prov = [p for p in parts if p.get("provided") is True]
        out.update(value=_yn(bool(prov)), value2=_yn(any(p.get("required") is True for p in prov)))
    elif name == "location":
        out.update(value=_yn(f.get("collected") is True), value2=_ynu(f.get("required")))
    elif name == "children_under_14":
        out.update(value=_ynu(f.get("accepts_children")), value2=_ynu(f.get("guardian_consent")))
    elif name == "withdrawal":
        out["value"] = _yn({"in_app", "web"} & {m.get("channel") for m in lst("methods")})
    return out


# ---------- 정답 사실 → 판정용 가짜 항목 (n3_judge를 그대로 쓰려고) ----------
def field_from_facts(name, g):
    if g.get("found") != "Y":
        return {"found": False}
    v, v2 = g.get("value", ""), g.get("value2", "")
    ev = lambda t: [{"text": t, "article": None, "verified": True}]  # noqa: E731
    f = {"found": True, "evidence": ev("정답")}
    if name == "collected_items":
        f["items"] = ([{"data_type": "sensitive", "required": True}] if v == "Y" else []) + \
                     ([{"data_type": "location", "required": True}] if v2 == "Y" else []) + \
                     [{"data_type": "identity", "required": True}]
    elif name == "purposes":
        f["items"] = [{"purpose_type": "ads" if v == "Y" else "service", "required": True}]
    elif name == "retention":
        f["items"] = [{"data": "기록", "after_withdrawal": True, "legal_basis": None if v2 == "Y" else "관계 법령",
                       "period_months": None if v2 == "Y" else 1}] if v == "Y" else []
    elif name == "third_party":
        f.update(provides=v == "Y", recipients=[{"purpose_type": "ads" if v2 == "Y" else "service"}] if v == "Y" else [])
    elif name == "outsourcing":
        f["contractors"] = [{"name": "업체"}] if v == "목록" else []
        f["evidence"] = ev("업무를 위탁하지 않습니다" if v == "없음" else "업무를 위탁할 수 있습니다")
    elif name == "overseas_transfer":
        f["transfers"] = [{"data_types": ["contact"] if v2 == "Y" else ["device"]}] if v == "목록" else []
        f["evidence"] = ev("국외로 이전하지 않습니다" if v == "없음" else "국외로 이전할 수 있습니다")
    elif name == "ads_marketing":
        f["personalized_ads"] = {"provided": v == "Y", "required": v2 == "Y"}
    elif name == "location":
        f.update(collected=v == "Y", required={"Y": True, "N": False}.get(v2), purpose="정답")
    elif name == "children_under_14":
        f.update(accepts_children={"Y": True, "N": False}.get(v), guardian_consent={"Y": True, "N": False}.get(v2))
    elif name == "withdrawal":
        f["methods"] = [{"channel": "in_app" if v == "Y" else "customer_center"}]
    return f


def count_ok(gold, ai):
    try:
        g, a = int(gold), int(ai)
    except (TypeError, ValueError):
        return None
    return abs(a - g) <= max(1, int(g * 0.2))  # 정답의 20%(내림) 또는 1개까지


def skip_value2(name, key, gold):
    """만 14세 미만 가입을 받지 않으면(value N) 보호자 동의(value2)는 평가하지 않는다 (2026-11-30 합의)"""
    return name == "children_under_14" and key == "value2" and gold.get("value") == "N"


def compare_field(name, gold, ai_field):
    """(사실 일치, 신호등 일치, 개수 일치 또는 None, ai 사실)"""
    ai = facts_from_field(name, ai_field)
    ok = gold.get("found") == ai["found"]
    if ok and gold.get("found") == "Y":
        for k in ("value", "value2"):
            if k in FACTS[name] and gold.get(k) and not skip_value2(name, k, gold):
                ok = ok and gold[k] == ai.get(k)
    lv = J.RULES[J.judge_field(name, field_from_facts(name, gold))[0]][0] == J.RULES[J.judge_field(name, ai_field)[0]][0]
    cnt = count_ok(gold.get("count"), ai.get("count")) if "count" in FACTS[name] and gold.get("count") else None
    return ok, lv, cnt, ai


# ---------- 입출력 ----------
def read_golden(path=GOLDEN):
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8-sig", newline="") as f:
        return [{k: (v or "").strip() for k, v in row.items()} for row in csv.DictReader(f)]


def write_golden(rows, path=GOLDEN):
    with open(path, "w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=COLUMNS, lineterminator="\n")
        w.writeheader()
        w.writerows(rows)


def check_row(r):
    """정답 줄의 값 형식 문제 목록"""
    probs = []
    if r["field"] not in FACTS:
        return [f"field '{r['field']}'가 10개 항목이 아님"]
    if r["found"] not in ("Y", "N", ""):
        probs.append(f"found는 Y/N (지금 '{r['found']}')")
    for k in ("value", "value2"):
        if r.get(k) and k in FACTS[r["field"]] and r[k] not in FACTS[r["field"]][k][1]:
            probs.append(f"{k}는 {'/'.join(FACTS[r['field']][k][1])} (지금 '{r[k]}')")
        if r.get(k) and k not in FACTS[r["field"]]:
            probs.append(f"{LABEL[r['field']]}에는 {k}를 쓰지 않음")
    if r.get("count") and not r["count"].isdigit():
        probs.append(f"count는 숫자 (지금 '{r['count']}')")
    return probs


def filled(rows):
    """found가 채워진 줄만 (빈 줄 = 아직 안 채움)"""
    return [r for r in rows if r.get("found")]


def load_ai(app_id):
    path = P("data", "results", f"{app_id}.json")
    if not os.path.exists(path):
        return None
    r = json.load(open(path, encoding="utf-8"))
    return r.get("extracted") if r.get("status") == "ok" else None


def evaluate(gold_rows, ai_by_app):
    """gold_rows(채워진 줄) × AI → (항목별 통계, 줄별 상세)"""
    stats = {f: {"n": 0, "fact": 0, "level": 0, "cnt_n": 0, "cnt": 0} for f in FIELDS}
    detail = []
    for g in gold_rows:
        ai = ai_by_app.get(g["app_id"])
        if ai is None or g["field"] not in FACTS:
            continue
        af = (ai.get("fields") or {}).get(g["field"])
        ok, lv, cnt, facts = compare_field(g["field"], g, af)
        s = stats[g["field"]]
        s["n"] += 1
        s["fact"] += ok
        s["level"] += lv
        if cnt is not None:
            s["cnt_n"] += 1
            s["cnt"] += cnt
        ev = ((af or {}).get("evidence") or [{}])[0].get("text", "") if isinstance(af, dict) else ""
        detail.append({"app_id": g["app_id"], "field": g["field"], "fact_match": int(ok), "level_match": int(lv),
                       "count_match": "" if cnt is None else int(cnt),
                       **{f"gold_{k}": g.get(k, "") for k in ("found", "value", "value2", "count")},
                       **{f"ai_{k}": facts.get(k, "") for k in ("found", "value", "value2", "count")},
                       "gold_evidence": g.get("evidence", ""), "ai_evidence": ev[:200]})
    return stats, detail


def pct(a, b):
    return f"{a / b * 100:5.1f}%" if b else "   - "


def git_hash(path):
    try:
        return subprocess.run(["git", "log", "-1", "--format=%h", "--", path], cwd=ROOT, capture_output=True,
                              text=True).stdout.strip() or "?"
    except OSError:
        return "?"


def compare_files(path_a, path_b):
    """정답 파일 두 개(예: 사람 vs Claude)를 같은 (앱, 항목)끼리 비교. 다른 곳은 원문을 다시 보고 정답을 고친다."""
    def first_rows(path):
        out = {}
        for r in filled(read_golden(path)):
            out.setdefault((r["app_id"], r["field"]), r)
        return out

    a, b = first_rows(path_a), first_rows(path_b)
    both = sorted(set(a) & set(b), key=lambda k: (k[0], FIELDS.index(k[1]) if k[1] in FIELDS else 99))
    if not both:
        print("두 파일에 같이 채워진 (app_id, field)가 없어요.")
        return
    keys = ("found", "value", "value2")
    stats = {f: [0, 0, 0, 0] for f in FIELDS}  # 사실 같음, 신호등 같음, 개수 같음, n
    diffs = []
    one_sided = []
    for k in both:
        ra, rb = a[k], b[k]
        fld = k[1]
        # 한쪽만 채운 칸(value·value2)은 비교에서 빼고 따로 센다: 빈칸은 "판단 보류"라 다르다고 볼 수 없음
        if skip_value2(fld, "value2", ra) or skip_value2(fld, "value2", rb):
            ra, rb = {**ra, "value2": ""}, {**rb, "value2": ""}
        half = [x for x in ("value", "value2") if bool(ra.get(x)) != bool(rb.get(x))]
        same = all(ra.get(x, "") == rb.get(x, "") for x in keys if x not in half)
        if half:
            one_sided.append((k, half, ra, rb))
            ra = {**ra, **{x: "" for x in half}}
            rb = {**rb, **{x: "" for x in half}}
        la = J.RULES[J.judge_field(fld, field_from_facts(fld, ra))[0]][0]
        lb = J.RULES[J.judge_field(fld, field_from_facts(fld, rb))[0]][0]
        cnt = count_ok(ra.get("count"), rb.get("count")) if ra.get("count") and rb.get("count") else None
        s = stats[fld]
        s[0] += same
        s[1] += la == lb
        s[2] += bool(cnt)
        s[3] += 1
        if not same or cnt is False:
            diffs.append((k, ra, rb, la, lb))
    name_a, name_b = os.path.basename(path_a), os.path.basename(path_b)
    print(f"{name_a} vs {name_b}: 같이 채운 칸 {len(both)}개 (앱 {len({k[0] for k in both})}개)\n")
    print(f"{'항목':14} {'사실 같음':>9} {'신호등 같음':>10}  n")
    for fld in FIELDS:
        s = stats[fld]
        if s[3]:
            print(f"  {LABEL[fld]:12} {pct(s[0], s[3]):>9} {pct(s[1], s[3]):>10}  {s[3]}")
    tot = [sum(s[i] for s in stats.values()) for i in range(4)]
    print(f"  {'전체':12} {pct(tot[0], tot[3]):>9} {pct(tot[1], tot[3]):>10}  {tot[3]}")
    if one_sided:
        print(f"\n한쪽만 채운 칸 {len(one_sided)}개 (비교에서 뺌. 정답을 채울지 정하기)")
        for (app, fld), half, ra, rb in one_sided:
            got = ", ".join(f"{x}: {ra.get(x) or '빈칸'} vs {rb.get(x) or '빈칸'}" for x in half)
            print(f"  {app:12} {LABEL[fld]:10} {got}")
    if diffs:
        print(f"\n다른 곳 {len(diffs)}개 (found·value·value2 (count) / 신호등) → 원문을 다시 보고 정답을 정해요")
        fmt = lambda r: "·".join(x for x in (r.get("found", ""), r.get("value", ""), r.get("value2", "")) if x) + \
            (f" ({r['count']})" if r.get("count") else "")  # noqa: E731
        for (app, fld), ra, rb, la, lb in diffs:
            lv = "" if la == lb else f"  신호등 {la}≠{lb}"
            print(f"  {app:12} {LABEL[fld]:10} {fmt(ra):16} vs {fmt(rb):16}{lv}")
            if rb.get("memo"):
                print(f"  {'':12} {'':10} └ {name_b} 메모: {rb['memo'][:90]}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--note", default="", help="이번 회차에 바꾼 것 (회차 기록에 남김)")
    ap.add_argument("--no-save", action="store_true")
    ap.add_argument("--agreement", action="store_true", help="같은 앱을 여러 사람이 채운 줄끼리 비교 (T11)")
    ap.add_argument("--template", action="store_true", help="golden.csv에 '완료' 앱의 빈 줄 추가")
    ap.add_argument("--golden", default=GOLDEN, help="정답 파일 (기본 data/golden.csv. 예: data/golden_claude.csv)")
    ap.add_argument("--compare", nargs=2, metavar=("A", "B"),
                    help="정답 파일 두 개를 항목별로 비교 (예: 사람 data/golden.csv vs Claude data/golden_claude.csv)")
    a = ap.parse_args()

    if a.compare:
        compare_files(*a.compare)
        return

    rows = read_golden(a.golden)

    if a.template:
        with open(P("data", "apps.csv"), encoding="utf-8-sig", newline="") as f:
            apps = [x for x in csv.DictReader(f) if x["status"] == "완료"]
        have = {(r["app_id"], r["field"]) for r in rows}
        added = 0
        for i, x in enumerate(apps):
            for fld in FIELDS:
                if (x["app_id"], fld) not in have:
                    rows.append({**{c: "" for c in COLUMNS}, "app_id": x["app_id"], "field": fld,
                                 "author": "A" if i % 2 == 0 else "B"})
                    added += 1
        write_golden(rows)
        print(f"data/golden.csv: 빈 줄 {added}개 추가 (앱 {len(apps)}개 × 10항목, 담당 A/B 번갈아)")
        return

    probs = [(r["app_id"], r["field"], p) for r in filled(rows) for p in check_row(r)]
    if probs:
        print("❌ golden.csv 형식 문제 (고친 뒤 다시 실행):")
        for app, fld, p in probs[:30]:
            print(f"   {app} / {fld}: {p}")
        sys.exit(1)

    if a.agreement:
        by = {}
        for r in filled(rows):
            by.setdefault((r["app_id"], r["field"]), []).append(r)
        pairs = {k: v for k, v in by.items() if len({x["author"] for x in v}) >= 2}
        if not pairs:
            print("두 사람 이상이 채운 (app_id, field)가 없어요. 같은 앱을 author만 다르게 한 번 더 채워 주세요.")
            return
        diff = 0
        for (app, fld), v in sorted(pairs.items()):
            keys = ("found", "value", "value2", "count")
            vals = {x["author"]: tuple(x.get(k, "") for k in keys) for x in v}
            if len(set(vals.values())) > 1:
                diff += 1
                print(f"⚠️ {app} {LABEL[fld]}: " + " / ".join(f"{au}={'·'.join(t)}" for au, t in vals.items()))
        print(f"\n두 사람 일치 {len(pairs) - diff}/{len(pairs)}. 다른 항목은 docs/golden-guide.md를 보완하고 다시 맞춰 보기")
        return

    # 같은 (앱, 항목)을 여러 사람이 채웠으면 먼저 나온 줄(담당자 줄)만 평가에 쓴다. 나머지는 --agreement용
    seen, gold = set(), []
    for r in filled(rows):
        if (r["app_id"], r["field"]) not in seen:
            seen.add((r["app_id"], r["field"]))
            gold.append(r)
    apps = sorted({r["app_id"] for r in gold})
    ai = {x: load_ai(x) for x in apps}
    missing = [x for x in apps if ai[x] is None]
    stats, detail = evaluate(gold, {k: v for k, v in ai.items() if v is not None})
    n_apps = len(apps) - len(missing)
    print(f"정답 앱 {len(apps)}개 중 AI 결과 있음 {n_apps}개" + (f" (결과 없음: {', '.join(missing)})" if missing else ""))
    print(f"\n{'항목':14} {'사실 일치':>9} {'신호등 일치':>10} {'개수(±20%)':>10}  n")
    tot = [0, 0, 0]
    for fld in FIELDS:
        s = stats[fld]
        tot[0] += s["fact"]
        tot[1] += s["level"]
        tot[2] += s["n"]
        mark = "✅" if s["n"] and s["fact"] / s["n"] >= TARGET else ("❌" if s["n"] else "  ")
        print(f"{mark}{LABEL[fld]:12} {pct(s['fact'], s['n']):>9} {pct(s['level'], s['n']):>10} "
              f"{pct(s['cnt'], s['cnt_n']):>10}  {s['n']}")
    print(f"  {'전체':12} {pct(tot[0], tot[2]):>9} {pct(tot[1], tot[2]):>10}             {tot[2]}  (목표 항목마다 85%)")

    wrong = [d for d in detail if not d["fact_match"]]
    if wrong:
        print(f"\n틀린 사례 {len(wrong)}개 (정답 → AI, found·value·value2)")
        for d in wrong:
            g = "·".join(x for x in (d["gold_found"], d["gold_value"], d["gold_value2"]) if x)
            x = "·".join(str(v) for v in (d["ai_found"], d["ai_value"], d["ai_value2"]) if v != "")
            print(f"  {d['app_id']:13} {LABEL[d['field']]:10} {g:14} → {x:14} AI 근거: {d['ai_evidence'][:60]}")

    if a.no_save or not detail:
        return
    os.makedirs(P("data", "eval"), exist_ok=True)
    today = datetime.now(timezone(timedelta(hours=9))).strftime("%Y-%m-%d")
    n = len(glob.glob(P("data", "eval", f"{today}_v*.csv"))) + 1
    out = P("data", "eval", f"{today}_v{n}.csv")
    with open(out, "w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(detail[0]), lineterminator="\n")
        w.writeheader()
        w.writerows(detail)
    hist = P("data", "eval", "rounds.md")
    new = not os.path.exists(hist)
    with open(hist, "a", encoding="utf-8", newline="\n") as f:
        if new:
            f.write("# 정확도 평가 회차 기록 (T15·T16)\n\n`python data/scripts/evaluate.py --note \"바꾼 것\"`이 한 줄씩 추가한다. "
                    "값은 사실 일치율 (괄호: 신호등 일치율).\n\n| 회차 | 날짜 | DSL 커밋 | 앱 | 바꾼 것 | " +
                    " | ".join(LABEL[x] for x in FIELDS) + " | 전체 |\n|" + "---|" * (len(FIELDS) + 6) + "\n")
        cells = [f"{stats[x]['fact'] / stats[x]['n'] * 100:.0f}% ({stats[x]['level'] / stats[x]['n'] * 100:.0f}%)"
                 if stats[x]["n"] else "-" for x in FIELDS]
        f.write(f"| {today}_v{n} | {today} | {git_hash('dify/dongjeon.yml')} | {n_apps} | {a.note or '-'} | "
                + " | ".join(cells) + f" | {tot[0] / tot[2] * 100:.0f}% ({tot[1] / tot[2] * 100:.0f}%) |\n")
    print(f"\n저장: {os.path.relpath(out, ROOT)}, data/eval/rounds.md에 회차 추가")


if __name__ == "__main__":
    main()
