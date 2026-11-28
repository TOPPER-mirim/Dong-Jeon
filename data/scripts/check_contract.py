"""A 묶음 계약 파일 일관성 검사. 레포 루트에서: python data/scripts/check_contract.py
계약(prompts/, docs/api.md, docs/mock/)을 바꾼 뒤에는 PR 전에 꼭 실행한다.
필요: pip install jsonschema
"""
import json
import os
import re
import subprocess
import sys

import jsonschema

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
P = lambda *a: os.path.join(ROOT, *a)  # noqa: E731
problems = []

ext_schema = json.load(open(P("prompts", "schema.json"), encoding="utf-8"))
res_schema = json.load(open(P("docs", "result.schema.json"), encoding="utf-8"))
jsonschema.Draft202012Validator.check_schema(ext_schema)
jsonschema.Draft202012Validator.check_schema(res_schema)
EXT = jsonschema.Draft202012Validator(ext_schema)
RES_BRANCH = {st: jsonschema.Draft202012Validator({"$defs": res_schema["$defs"], "$ref": f"#/$defs/{st}"})
              for st in ("ok", "error")}

# 1) 예시 추출 결과가 스키마에 맞고, 근거 문장이 예시 약관에 그대로 있는지
sample = json.load(open(P("prompts", "examples", "oomarket_filled.json"), encoding="utf-8"))
policy = open(P("prompts", "examples", "oomarket_policy.txt"), encoding="utf-8").read()
problems += [f"sample schema: {e.message}" for e in EXT.iter_errors(sample)]
for k, f in sample["fields"].items():
    for ev in f["evidence"]:
        if ev["text"] not in policy:
            problems.append(f"sample evidence not in policy ({k}): {ev['text'][:30]}")
        if ev["article"] and ev["article"].split()[0] not in policy:
            problems.append(f"sample article not in policy ({k}): {ev['article']}")

# 2) 목업이 결과 스키마에 맞고, extracted가 추출 스키마에 맞는지
for name in ("result_ok", "result_unknown", "result_error"):
    d = json.load(open(P("docs", "mock", f"{name}.json"), encoding="utf-8"))
    branch = RES_BRANCH.get(d.get("status"))
    if branch is None:
        problems.append(f"{name}: status는 ok 또는 error")
        continue
    problems += [f"{name} {e.json_path}: {e.message[:120]}" for e in branch.iter_errors(d)]
    if d["status"] == "ok":
        problems += [f"{name}.extracted: {e.message}" for e in EXT.iter_errors(d["extracted"])]
        if d["shown_count"] != len(d["cards"]) or sum(d["level_counts"].values()) != len(d["cards"]):
            problems.append(f"{name}: shown_count/level_counts mismatch")
        if d["optional_count"] != len(d["optional_items"]):
            problems.append(f"{name}: optional_count mismatch")

# 3) few-shot 예시 조각이 스키마에 맞고 근거가 원문에 있는지
md = open(P("prompts", "fewshot.md"), encoding="utf-8").read()
fields = ext_schema["properties"]["fields"]["properties"]
src = None
for lang, body in re.findall(r"```(json)?\n(.*?)```", md, re.S):
    if not lang:
        src = body
        continue
    for k, v in json.loads(body).items():
        sub = {"$defs": ext_schema["$defs"], **(ext_schema["properties"]["consent_items"] if k == "consent_items" else fields[k])}
        problems += [f"fewshot {k}: {e.message}" for e in jsonschema.Draft202012Validator(sub).iter_errors(v)]
        for ev in v.get("evidence", []) if isinstance(v, dict) else []:
            if not src or ev["text"] not in src:
                problems.append(f"fewshot evidence not in source ({k}): {ev['text'][:30]}")

# 4) 규칙 테스트
# Windows(cp949)에서도 한글 출력이 깨지지 않도록 UTF-8로 주고받는다
r = subprocess.run([sys.executable, P("data", "scripts", "test_judge.py")], capture_output=True, text=True,
                   encoding="utf-8", env={**os.environ, "PYTHONIOENCODING": "utf-8"})
if r.returncode != 0:
    problems.append("test_judge 실패:\n" + r.stdout)

# 5) 규칙 문서에 있는 규칙 ID와 코드의 규칙 ID가 같은지
sys.path.insert(0, P("data", "scripts"))
import judge  # noqa: E402
doc_ids = set(re.findall(r"\|\s*(R-[A-Z]{2}-\d{2})\s*\|", open(P("prompts", "rules.md"), encoding="utf-8").read()))
code_ids = set(judge.RULES) | {"R-OV-01", "R-OV-02", "R-OV-03", "R-OV-04"}
if doc_ids != code_ids:
    problems.append(f"rules.md와 judge.py 규칙 ID 불일치: 문서만 {doc_ids - code_ids}, 코드만 {code_ids - doc_ids}")

# 6) 추출 프롬프트(T06)가 fields.md·terms.md·fewshot.md·extract_rules.md 최신 내용으로 만들어져 있는지
r = subprocess.run([sys.executable, P("data", "scripts", "build_extract_prompt.py"), "--check"], capture_output=True,
                   text=True, encoding="utf-8", env={**os.environ, "PYTHONIOENCODING": "utf-8"})
if r.returncode != 0:
    problems.append(r.stdout.strip())

print("\n".join(problems) if problems else "계약 검사 통과")
sys.exit(1 if problems else 0)
