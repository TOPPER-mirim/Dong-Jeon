# Dify 코드 노드: [1] 원문 확보 - 이미지 정리
# 입력 변수: llm_text ([1] 원문 확보 - 이미지 LLM 노드의 text)
# 출력 변수: source_text, consent_ui, error_code, source_type (모두 String)
# LLM 출력 형식은 prompts/transcribe_prompt.md 참고.
# consent_ui는 JSON 문자열: [{"label", "required", "checked_by_default"}, ...]
#   → T06이 id(c1, c2…)와 related_fields를 붙여 prompts/schema.json의 consent_items로 만든다.
import json
import re


def _parse_json(s: str):
    s = (s or "").strip()
    # ```json ... ``` 로 감싸 온 경우 벗겨낸다
    m = re.search(r"```(?:json)?\s*(.*?)```", s, re.S)
    if m:
        s = m.group(1).strip()
    try:
        return json.loads(s)
    except ValueError:
        pass
    # 앞뒤에 설명 문장이 붙은 경우: 첫 { 부터 마지막 } 까지
    i, j = s.find("{"), s.rfind("}")
    if i != -1 and j > i:
        try:
            return json.loads(s[i:j + 1])
        except ValueError:
            return None
    return None


def _tri(v):
    return v if isinstance(v, bool) else None


def main(llm_text: str) -> dict:
    out = {"source_text": "", "consent_ui": "", "error_code": "", "source_type": "image"}
    d = _parse_json(llm_text)
    if not isinstance(d, dict):
        out["error_code"] = "INTERNAL"
        return out
    if d.get("readable") is False:
        out["error_code"] = "UNREADABLE"
        return out
    if d.get("is_policy") is False:
        out["error_code"] = "NOT_A_POLICY"
        return out

    text = d.get("text") or ""
    if not text.strip():
        out["error_code"] = "UNREADABLE"
        return out

    items = []
    for it in d.get("consent_ui") or []:
        if not isinstance(it, dict) or not str(it.get("label") or "").strip():
            continue
        items.append({
            "label": str(it["label"]).strip(),
            "required": _tri(it.get("required")),
            "checked_by_default": _tri(it.get("checked_by_default")),
        })
    out["source_text"] = text
    out["consent_ui"] = json.dumps(items, ensure_ascii=False) if items else ""
    return out
