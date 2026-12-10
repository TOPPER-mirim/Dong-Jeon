# Dify 코드 노드: [4] 요약 준비  (T09)
# 입력 변수: judged    (String) ← [3] 신호등 판정 › judged
#            extracted (String) ← [3] 근거 검증 › extracted
# 출력 변수: llm_input (String) → [4] 요약 생성(LLM) USER의 {{llm_input}}
#
# 요약 LLM에 줄 재료만 골라 짧게 만든다. 약관 원문 전체는 넣지 않는다 (판정 결과 + 검증된 추출 값 + 근거 앞부분만).
# 등급·이유는 이미 정해졌으니 LLM은 문장만 만든다 (prompts/summary_prompt.md).
import json
import re

EVIDENCE_CHARS = 150  # 카드마다 근거 앞부분 몇 글자까지 줄지
EVIDENCE_COUNT = 2

# 법정 보존 기간 상한 (개월). n3_judge.py의 LEGAL_MAX_MONTHS와 같아야 한다 (test_nodes.py가 확인)
LEGAL_MAX_MONTHS = [
    (r"표시|광고", 6),
    (r"계약|청약", 60),
    (r"결제|대금|재화|공급", 60),
    (r"불만|분쟁", 36),
    (r"접속\s*기록|로그|접속\s*로그|IP", 3),
]


def _legal_max(data):
    for pattern, months in LEGAL_MAX_MONTHS:
        if re.search(pattern, data or ""):
            return months
    return None


# 주민등록번호. n3_judge.py의 RRN과 같아야 한다 (test_nodes.py가 확인)
RRN = re.compile(r"주민\s*(등록)?\s*번호|resident\s*registration", re.I)


def _ci_hits(rule_id, items):
    """n3_judge._ci_hits와 같은 기준: R-CI-01·91 주민등록번호, R-CI-03 그 밖의 민감정보, R-CI-02 위치"""
    req = [i for i in items if i.get("required") is True]
    if rule_id == "R-CI-02":
        return [i for i in req if i.get("data_type") == "location"]
    sens = [i for i in req if i.get("data_type") == "sensitive"]
    return [i for i in sens if bool(RRN.search(str(i.get("name") or ""))) == (rule_id != "R-CI-03")]


def _ret(i):
    basis = i.get("legal_basis") or "법 근거 없음"
    return f"{i.get('data')} — {i.get('period_text') or '기간 미상'}, {basis}"


def trigger_of(rule_id, f):
    """판정 규칙을 일으킨 항목을 한 줄로 (요약 LLM이 카드 제목을 이 항목에 대해 쓰게).
    쿠팡 2026-11-30: '탈퇴 후 90일, 법 근거 없음'으로 주의인데 제목은 '결제 기록 5년'(법정 보관)으로 나와 이유와 어긋났음."""
    f = f if isinstance(f, dict) else {}
    lst = lambda k: [x for x in (f.get(k) or []) if isinstance(x, dict)]  # noqa: E731
    items = lst("items")
    if rule_id == "R-RE-02":
        hot = [i for i in items if i.get("after_withdrawal") and (
            i.get("legal_basis") is None or (_legal_max(i.get("data")) is not None and (
                not isinstance(i.get("period_months"), (int, float)) or i["period_months"] > _legal_max(i.get("data")))))]
        return "탈퇴 후에도 보관: " + "; ".join(_ret(i) for i in hot[:3]) if hot else None
    if rule_id == "R-RE-01":
        hot = [i for i in items if i.get("after_withdrawal")]
        return "탈퇴 후에도 법에 따라 보관: " + "; ".join(_ret(i) for i in hot[:3]) if hot else None
    if rule_id in ("R-TP-01", "R-TP-02"):
        rec = lst("recipients")
        if rule_id == "R-TP-01":
            rec = [r for r in rec if r.get("purpose_type") in ("ads", "marketing")]
        return "받는 곳: " + "; ".join(f"{r.get('name')}({r.get('purpose')})" for r in rec[:3]) if rec else None
    if rule_id == "R-OS-01":
        con = lst("contractors")
        return "맡는 업체: " + ", ".join(str(c.get("name")) for c in con[:4]) if con else None
    if rule_id in ("R-OT-01", "R-OT-02"):
        tr = lst("transfers")
        if rule_id == "R-OT-01":
            tr = [t for t in tr if {"contact", "location"} & set(t.get("data_types") or [])]
        return "해외로: " + "; ".join(f"{t.get('recipient')}({t.get('country')}) {', '.join(t.get('data_items') or [])}"
                                       for t in tr[:3]) if tr else None
    if rule_id in ("R-CI-01", "R-CI-02", "R-CI-03", "R-CI-91"):
        hot = [i.get("name") for i in _ci_hits(rule_id, items)]
        if rule_id == "R-CI-91":
            return "본인확인기관이 처리: " + ", ".join(map(str, hot[:4])) if hot else None
        return "꼭 내야 하는 정보: " + ", ".join(map(str, hot[:4])) if hot else None
    if rule_id == "R-PU-01":
        hot = [i.get("purpose") for i in items if i.get("required") is True and i.get("purpose_type") in ("ads", "marketing")]
        return "꼭 동의해야 하는 목적: " + ", ".join(map(str, hot[:3])) if hot else None
    return None


def build(judged, extracted):
    fields = extracted.get("fields") or {}
    facts = {}
    for k, f in fields.items():
        if isinstance(f, dict) and f.get("found"):
            facts[k] = {kk: vv for kk, vv in f.items() if kk not in ("found", "evidence")}
    cards = []
    unknown = []
    for c in judged.get("cards") or []:
        if c.get("level") == "unknown":
            unknown.append(c.get("field_label"))
            continue
        cards.append({
            "field": c.get("field"), "field_label": c.get("field_label"), "level": c.get("level"),
            "reason": c.get("reason"),
            # 판정에 걸린 항목. 카드 제목은 이것에 대해 쓴다 (summary_prompt.md)
            "trigger": trigger_of(c.get("rule_id"), fields.get(c.get("field"))),
            "evidence": [str(e.get("text") or "")[:EVIDENCE_CHARS] for e in (c.get("evidence") or [])[:EVIDENCE_COUNT]],
        })
    action = judged.get("summary_action_line")
    return {
        "app_name": extracted.get("app_name"),
        "overall": judged.get("overall"),
        "summary_lines_needed": 2 if action else 3,
        "summary_last_line": action,
        "cards": cards,
        "unknown_fields": unknown,
        "optional_items": [{"id": o.get("id"), "label": o.get("label"), "level": o.get("level"),
                            "related_fields": o.get("related_fields")} for o in judged.get("optional_items") or []],
        "withdrawal": facts.get("withdrawal"),
        "facts": facts,
    }


def main(judged: str, extracted: str) -> dict:
    return {"llm_input": json.dumps(build(json.loads(judged), json.loads(extracted)), ensure_ascii=False)}
