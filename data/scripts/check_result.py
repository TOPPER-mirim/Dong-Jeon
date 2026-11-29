"""Dify 최종 결과(result)가 계약(docs/api.md)에 맞는지 검사한다 (T09 완료 확인용).

레포 루트에서:
  python data/scripts/check_result.py 결과1.json [결과2.json ...]

- 결과.json: Dify 끝 노드의 result. 끝 노드 출력 전체({"result": "..."})나 JSON 문자열이어도 된다.
검사: docs/result.schema.json / 법률 용어·글자 수·없는 숫자·없는 메뉴 경로 (dify/nodes/n4_assemble.py와 같은 검사) /
      분석 날짜·법률 자문 아님 문구 / cards 정렬 / level_counts·shown_count가 cards와 맞는지
"""
import importlib.util
import json
import os
import sys

import jsonschema

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
_s = importlib.util.spec_from_file_location("n4_assemble", os.path.join(ROOT, "dify", "nodes", "n4_assemble.py"))
asm = importlib.util.module_from_spec(_s)
_s.loader.exec_module(asm)
SCHEMA = jsonschema.Draft202012Validator(json.load(open(os.path.join(ROOT, "docs", "result.schema.json"), encoding="utf-8")))
ORDER = {"danger": 0, "caution": 1, "normal": 2, "unknown": 3}


def load(path):
    d = json.load(open(path, encoding="utf-8"))
    if isinstance(d, dict) and "result" in d and "status" not in d:
        d = d["result"]
    return json.loads(d) if isinstance(d, str) else d


def check(r):
    probs = [f"스키마: {e.message}" for e in SCHEMA.iter_errors(r)]
    if r.get("status") != "ok" or probs:
        return probs
    known = asm.known_numbers(r["extracted"], {k: v for k, v in r.items() if k not in ("summary", "cards", "optional_items",
                                                                                   "withdraw_guide")},
                              [{k: v for k, v in c.items() if k != "title"} for c in r["cards"]])
    texts = [(s, "summary") for s in r["summary"]] + [(c["title"], "card_title") for c in r["cards"] if c["level"] != "unknown"]
    texts += [(o["title"], "optional_title") for o in r["optional_items"]] + [(o["desc"], "optional_desc") for o in r["optional_items"]]
    if r["withdraw_guide"]:
        texts.append((r["withdraw_guide"], "withdraw_guide"))
    wd = r["extracted"]["fields"]["withdrawal"]
    paths = " ".join(asm._squash(m.get("detail")) for m in wd.get("methods") or [])
    paths += " " + " ".join(asm._squash(e.get("text")) for e in wd.get("evidence") or [])
    for t, kind in texts:
        why = asm.problem(t, kind, known, paths if kind == "withdraw_guide" else None)
        if why:
            probs.append(f"문장 '{t}' → {why}")
    if r["disclaimer"] != asm.DISCLAIMER:
        probs.append("법률 자문 아님 문구가 다름")
    lv = [ORDER[c["level"]] for c in r["cards"]]
    if lv != sorted(lv):
        probs.append("cards가 위험→주의→보통→확인 불가 순이 아님")
    counts = {k: sum(1 for c in r["cards"] if c["level"] == k) for k in ORDER}
    if counts != r["level_counts"] or r["shown_count"] != len(r["cards"]):
        probs.append(f"level_counts/shown_count가 cards와 다름: {r['level_counts']} vs {counts}")
    if r["optional_count"] != len(r["optional_items"]):
        probs.append("optional_count가 optional_items 개수와 다름")
    return probs


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    bad = 0
    for path in sys.argv[1:]:
        r = load(path)
        probs = check(r)
        head = f"{os.path.basename(path)} ({r.get('app_name')}, {r.get('status')}"
        head += f", 종합 {r.get('overall')}, 카드 {r.get('shown_count')}개)" if r.get("status") == "ok" else ")"
        if probs:
            bad += 1
            print(f"❌ {head}\n   - " + "\n   - ".join(probs))
        else:
            print(f"✅ {head}")
            if r.get("status") == "ok":
                for s in r["summary"]:
                    print(f"     · {s}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
