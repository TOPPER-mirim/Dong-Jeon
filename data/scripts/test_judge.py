"""판정 규칙 테스트. 레포 루트에서 실행: python data/scripts/test_judge.py"""
import json
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.dirname(__file__))
import judge  # noqa: E402

cases = json.load(open(os.path.join(ROOT, "prompts", "rules_cases.json"), encoding="utf-8"))
fails = 0

for c in cases["field_cases"]:
    rule, note = judge.judge_field(c["field"], c["input"])
    level = judge.RULES[rule][0]
    ok = rule == c["expect_rule"] and level == c["expect_level"]
    if "expect_note" in c:
        ok = ok and note == c["expect_note"]
    if not ok:
        fails += 1
        print(f"FAIL {c['name']}: got {rule}/{level}/{note}")

for c in cases["overall_cases"]:
    got, _ = judge.overall_of(c["counts"])
    if got != c["expect"]:
        fails += 1
        print(f"FAIL {c['name']}: got {got}")

s = cases["sample_case"]
r = judge.judge(json.load(open(os.path.join(ROOT, s["input_file"]), encoding="utf-8")))
e = s["expect"]
checks = {
    "overall": r["overall"] == e["overall"],
    "level_counts": r["level_counts"] == e["level_counts"],
    "card_order": [c["field"] for c in r["cards"]] == e["card_order"],
    "optional_levels": {o["id"]: o["level"] for o in r["optional_items"]} == e["optional_levels"],
    "metrics": r["metrics"] == e["metrics"],
}
for k, ok in checks.items():
    if not ok:
        fails += 1
        print(f"FAIL sample {k}")

total = len(cases["field_cases"]) + len(cases["overall_cases"]) + len(checks)
print(f"{total - fails}/{total} 통과")
sys.exit(1 if fails else 0)
