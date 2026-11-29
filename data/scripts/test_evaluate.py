"""평가 스크립트(T15) 테스트. 레포 루트에서: python data/scripts/test_evaluate.py"""
import copy
import csv
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import evaluate as ev  # noqa: E402

ROOT = ev.ROOT
results = []


def case(name, cond):
    results.append((name, bool(cond)))


# 1) 정답 양식이 판정에 필요한 사실을 다 담는지: 규칙 사례 → 사실 → 가짜 항목 → 판정이 원래 등급과 같아야 함
cases = json.load(open(os.path.join(ROOT, "prompts", "rules_cases.json"), encoding="utf-8"))["field_cases"]
# 양식이 일부러 담지 않는 것: 위치정보 '목적이 안 적힘'(R-LO-02, 30개 앱 중 0개라 칸을 늘리지 않음)
SKIP = {"R-LO-02"}
bad = []
for c in cases:
    if c["expect_rule"] in SKIP:
        continue
    facts = ev.facts_from_field(c["field"], c["input"])
    back = ev.J.judge_field(c["field"], ev.field_from_facts(c["field"], facts))[0]
    if ev.J.RULES[back][0] != c["expect_level"]:
        bad.append(f"{c['name']}: {c['expect_rule']} → 사실 {facts} → {back}")
case(f"정답 사실만으로 판정해도 규칙 사례 {len(cases) - len(SKIP)}개의 등급이 같음 (R-LO-02 제외)" + (f": {bad}" if bad else ""),
     not bad)

# 2) 손으로 채운 OO마켓 추출 = 정답 → 자기 자신과 비교하면 100%
filled = json.load(open(os.path.join(ROOT, "prompts", "examples", "oomarket_filled.json"), encoding="utf-8"))
gold_rows = list(csv.DictReader(open(os.path.join(ROOT, "prompts", "examples", "oomarket_golden.csv"),
                                     encoding="utf-8-sig", newline="")))
gold_rows = [{k: (v or "").strip() for k, v in r.items()} for r in gold_rows]
case("예시 정답(oomarket_golden.csv) 10줄, 형식 문제 없음",
     len(gold_rows) == 10 and not [p for r in gold_rows for p in ev.check_row(r)])
st, det = ev.evaluate(gold_rows, {"oomarket": filled})
case("예시 정답 vs 손으로 채운 추출 = 사실·신호등·개수 모두 100%",
     all(s["fact"] == s["n"] == 1 and s["level"] == 1 for s in st.values()) and all(d["count_match"] in ("", 1) for d in det))

# 3) 실제 Dify 추출(T06 OO마켓 실행)과 비교 — 돌아가는지, 숫자가 그럴듯한지
ai = json.load(open(os.path.join(ROOT, "data", "runs", "t06_oomarket.json"), encoding="utf-8"))
st, det = ev.evaluate(gold_rows, {"oomarket": ai})
rate = sum(s["fact"] for s in st.values()) / sum(s["n"] for s in st.values())
case(f"T06 실제 추출(OO마켓) vs 예시 정답: 사실 일치율 {rate * 100:.0f}% (90% 이상)", rate >= 0.9)

# 4) 틀린 경우를 잡는지
wrong = copy.deepcopy(filled)
for rcp in wrong["fields"]["third_party"]["recipients"]:
    rcp["purpose_type"] = "service"  # 광고 목적을 서비스로 잘못 뽑음
wrong["fields"]["children_under_14"] = {"found": True, "evidence": [{"text": "x", "article": None}],
                                        "accepts_children": True, "guardian_consent": None, "method": None}
st, det = ev.evaluate(gold_rows, {"oomarket": wrong})
case("광고 목적 제3자를 서비스로 뽑으면 제3자 사실·신호등 모두 틀림 (위험→주의)",
     st["third_party"]["fact"] == 0 and st["third_party"]["level"] == 0)
case("정답은 '못 찾음'인데 AI가 찾았다고 하면 틀림", st["children_under_14"]["fact"] == 0)
fewer = copy.deepcopy(filled)
fewer["fields"]["collected_items"]["items"] = fewer["fields"]["collected_items"]["items"][:15]
st, det = ev.evaluate(gold_rows, {"oomarket": fewer})
case("수집 항목 수 18 → 15는 개수 맞음 (18의 20% = 3.6 → 3까지 허용), 사실도 맞음",
     st["collected_items"]["fact"] == 1 and det[0]["count_match"] == 1)
case("개수 허용 범위: 18 vs 14 틀림, 3 vs 4 맞음(±1), 0 vs 1 맞음",
     ev.count_ok("18", 14) is False and ev.count_ok("3", 4) is True and ev.count_ok("0", 1) is True)

# 5) 정답 양식 검사
r = {"app_id": "x", "field": "outsourcing", "found": "Y", "value": "있음", "value2": "Y", "count": "두 곳"}
p = ev.check_row(r)
case("양식 검사: 허용값이 아닌 값·쓰지 않는 칸·숫자가 아닌 개수를 잡음",
     any("value는" in x for x in p) and any("value2" in x for x in p) and any("count" in x for x in p))
case("FACTS가 10개 항목 모두 있음", set(ev.FACTS) == set(ev.FIELDS))

fails = [n for n, ok in results if not ok]
for n, ok in results:
    print(("통과 " if ok else "실패 ") + n)
print(f"{len(results) - len(fails)}/{len(results)} 통과")
sys.exit(1 if fails else 0)
