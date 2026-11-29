# Dify 코드 노드: [4] 요약 준비  (T09)
# 입력 변수: judged    (String) ← [3] 신호등 판정 › judged
#            extracted (String) ← [3] 근거 검증 › extracted
# 출력 변수: llm_input (String) → [4] 요약 생성(LLM) USER의 {{llm_input}}
#
# 요약 LLM에 줄 재료만 골라 짧게 만든다. 약관 원문 전체는 넣지 않는다 (판정 결과 + 검증된 추출 값 + 근거 앞부분만).
# 등급·이유는 이미 정해졌으니 LLM은 문장만 만든다 (prompts/summary_prompt.md).
import json

EVIDENCE_CHARS = 150  # 카드마다 근거 앞부분 몇 글자까지 줄지
EVIDENCE_COUNT = 2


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
