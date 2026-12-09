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

# 7) 요약 프롬프트(T09)의 법률 용어 표와 글자 수가 결과 조립 노드(n4_assemble.py)의 검사와 같은지
import importlib.util  # noqa: E402
_s = importlib.util.spec_from_file_location("n4_assemble", P("dify", "nodes", "n4_assemble.py"))
asm = importlib.util.module_from_spec(_s)
_s.loader.exec_module(asm)
sp = open(P("prompts", "summary_prompt.md"), encoding="utf-8").read()
rows = dict(re.findall(r"^\| ([^|\n]+?) \| ([^|\n]+?) \|$", sp, re.M))
doc_banned = {(w.strip(), alt) for words, alt in rows.items() if words != "쓰지 않는 말" and not words.startswith("---")
              for w in words.split(",")}
if doc_banned != set(asm.BANNED):
    problems.append(f"summary_prompt.md 용어 표와 n4_assemble.BANNED 불일치: 문서만 {doc_banned - set(asm.BANNED)}, "
                    f"코드만 {set(asm.BANNED) - doc_banned}")
for kind, label in [("summary", "summary 한 줄"), ("card_title", "card_titles"), ("optional_title", "title"),
                    ("optional_desc", "desc"), ("withdraw_guide", "withdraw_guide")]:
    if not re.search(rf"{re.escape(label)}: {asm.PROMPT_LEN[kind]}자 이하", sp):
        problems.append(f"summary_prompt.md에 '{label}: {asm.PROMPT_LEN[kind]}자 이하'가 없음 (n4_assemble.PROMPT_LEN과 맞추기)")
# 목업(docs/mock/result_*.json)이 결과 조립 검사를 통과하는지 (LLM 문장이 기본 문장으로 바뀌지 않아야 디자인과 같음)
for name in ("result_ok", "result_unknown"):
    m = json.load(open(P("docs", "mock", f"{name}.json"), encoding="utf-8"))
    known = asm.known_numbers(m)
    texts = [(s, "summary") for s in m["summary"]] + [(c["title"], "card_title") for c in m["cards"] if c["level"] != "unknown"]
    texts += [(o["desc"], "optional_desc") for o in m["optional_items"]] + [(o["title"], "optional_title") for o in m["optional_items"]]
    for t, kind in texts:
        why = asm.problem(t, kind, known)
        if why:
            problems.append(f"{name}: '{t}' → {why}")

# 8) catalog(T14): 목업과 (있으면) 실제 data/catalog.json이 catalog.schema.json + 결과 형식에 맞는지
import export_catalog  # noqa: E402
for path in (P("docs", "mock", "catalog.json"), P("data", "catalog.json")):
    if os.path.exists(path):
        problems += [f"{os.path.relpath(path, ROOT)}: {p}" for p in export_catalog.problems(json.load(open(path, encoding="utf-8")))]
# 9) 비교 문구 규칙(T13)·정확도 평가(T15) 테스트 (평가 사실이 판정 규칙과 어긋나지 않는지 포함)
for t in ("test_compare.py", "test_evaluate.py"):
    r = subprocess.run([sys.executable, P("data", "scripts", t)], capture_output=True, text=True,
                       encoding="utf-8", env={**os.environ, "PYTHONIOENCODING": "utf-8"})
    if r.returncode != 0:
        problems.append(f"{t} 실패:\n" + "\n".join(x for x in r.stdout.splitlines() if x.startswith("실패")))

# 10) 관련 법 조항 표: rules.md 8절과 앱 app/lib/api/legal_basis.dart가 같은지, 모든 항목(10개)에 조항이 있는지
rules_md = open(P("prompts", "rules.md"), encoding="utf-8").read()
sec = rules_md.split("## 8. 관련 법 조항", 1)[-1].split("\n---", 1)[0]
doc_law = {r[0]: tuple(x.strip() for x in r[1:]) for r in
           re.findall(r"^\| ([A-Za-z0-9_-]+) \| ([^|]+) \| ([^|]+) \| ([^|]+) \| ([^|]+) \|$", sec, re.M) if r[0] != "대상"}
dart = open(P("app", "lib", "api", "legal_basis.dart"), encoding="utf-8").read()
consts = dict(re.findall(r"static const (_\w+) = '([^']+)';", dart))
named = {}  # static const _locationUse = LegalBasis(...)
entry = r"LegalBasis\(\s*law: (\w+),\s*article: '([^']+)',\s*title: '([^']+)',\s*plain: '([^']+)',\s*\)"
for name, *vals in re.findall(rf"static const (_\w+) = {entry};", dart):
    named[name] = (consts.get(vals[0], vals[0]), *vals[1:])
code_law = {}
for row in re.finditer(rf"'([A-Za-z0-9_-]+)': ({entry}|_\w+),", dart):
    key, body = row.group(1), row.group(2)
    m = re.match(entry, body)
    code_law[key] = (consts.get(m.group(1), m.group(1)), *m.groups()[1:]) if m else named.get(body)
if doc_law != code_law:
    diff = {k for k in doc_law.keys() | code_law.keys() if doc_law.get(k) != code_law.get(k)}
    problems.append(f"rules.md 8절과 legal_basis.dart 관련 법 표 불일치: {sorted(diff)}")
fields = set(json.load(open(P("prompts", "schema.json"), encoding="utf-8"))["properties"]["fields"]["properties"])
if not fields <= doc_law.keys():
    problems.append(f"rules.md 8절에 관련 법이 없는 항목: {sorted(fields - doc_law.keys())}")
if {k for k in doc_law if k.startswith("R-")} - code_ids:
    problems.append(f"rules.md 8절에 없는 규칙 ID: {sorted({k for k in doc_law if k.startswith('R-')} - code_ids)}")

print("\n".join(problems) if problems else "계약 검사 통과")
sys.exit(1 if problems else 0)
