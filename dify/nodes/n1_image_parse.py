# Dify 코드 노드: [1] 원문 확보 - 이미지 정리
# 입력 변수: pages (Array[String]) ← [1] 원문 확보 - 이미지 (반복 노드)의 output
#            = 캡처 한 장마다 LLM이 옮겨 적은 결과(JSON 문자열), 화면 위→아래 순서
# 출력 변수: source_text, consent_ui, error_code, source_type (모두 String)
#
# 하는 일: 장별 결과를 순서대로 이어 붙여 원문 하나로 만든다.
#   - 모든 장에 반복되는 머리말·꼬리말(상단 제목, 하단 버튼)은 한 번만 남긴다
#   - 앞 장 끝과 다음 장 처음에 겹쳐 찍힌 줄은 한 번만 남긴다 (잘려서 일부만 보인 줄은 온전한 쪽을 남김)
#   - 체크박스(consent_ui)는 장 순서대로 모으고 같은 이름은 한 번만
# LLM 한 장 출력 형식은 prompts/transcribe_prompt.md 참고.
# consent_ui는 JSON 문자열: [{"label", "required", "checked_by_default"}, ...]
#   → T06이 id(c1, c2…)와 related_fields를 붙여 prompts/schema.json의 consent_items로 만든다.
import json
import re

# 잘린 줄을 "포함 관계"로 같은 줄로 볼 때 짧은 쪽의 최소 글자 수 (너무 짧으면 우연히 겹침)
MIN_PARTIAL_LEN = 8
# 앞 줄 끝부분 = 다음 줄 앞부분으로 겹친 것으로 볼 최소 글자 수 (문단 중간에서 장이 나뉜 경우)
MIN_JOIN_CHARS = 10
# 장과 장 사이에서 겹침을 찾을 최대 줄 수
MAX_OVERLAP_LINES = 30


def _parse_json(s):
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


def _key(line):
    """비교용 열쇠: 공백을 모두 뺀다. 같은 줄도 장마다 띄어쓰기가 다르게 옮겨 적히기 때문
    (2026-11-29 CapCut: "자격 증명" / "자격증명")"""
    return "".join(line.split())


def _join(a, b, allow_partial):
    """앞 장의 줄 a와 다음 장의 줄 b가 같은 줄(문단)이면 합친 줄을, 아니면 None을 돌려준다.
    비교는 공백을 무시한다. allow_partial=False면 (공백 말고) 글자가 모두 같을 때만 같은 줄로 본다."""
    ka, kb = _key(a), _key(b)
    if ka == kb:
        return a
    if not allow_partial:
        return None
    # 잘린 줄: 한쪽이 다른 쪽에 통째로 들어 있으면 온전한(긴) 쪽
    short, long_ = (ka, kb) if len(ka) <= len(kb) else (kb, ka)
    if len(short) >= MIN_PARTIAL_LEN and short in long_:
        return a if long_ == ka else b
    # 문단 중간에서 장이 나뉨: a의 끝부분 = b의 앞부분 → 겹친 글자를 한 번만 남기고 잇는다
    for s in range(min(len(ka), len(kb)), MIN_JOIN_CHARS - 1, -1):
        if ka.endswith(kb[:s]):
            # b에서 공백이 아닌 글자 s개가 끝나는 위치를 찾아, 그 뒤(원래 띄어쓰기 그대로)를 a에 붙인다
            seen = 0
            for cut, ch in enumerate(b):
                if not ch.isspace():
                    seen += 1
                    if seen == s:
                        return a.rstrip() + b[cut + 1:]
    return None


def _strip_repeated_edges(pages):
    """모든 장(2장 이상)의 첫 줄이 같으면 2번째 장부터, 마지막 줄이 같으면 마지막 장 전까지 지운다."""
    if len(pages) < 2 or any(not p for p in pages):
        return pages
    pages = [list(p) for p in pages]
    if len({_key(p[0]) for p in pages}) == 1:
        for p in pages[1:]:
            p.pop(0)
    if all(pages) and len({_key(p[-1]) for p in pages}) == 1:
        for p in pages[:-1]:
            p.pop()
    return pages


def merge_pages(pages):
    """pages: 장별 줄 목록의 목록 → 이어 붙인 줄 목록"""
    pages = _strip_repeated_edges([p for p in pages if p])
    merged = []
    for page in pages:
        if not merged:
            merged = list(page)
            continue
        overlap, joined = 0, None
        for k in range(min(len(merged), len(page), MAX_OVERLAP_LINES), 0, -1):
            tail, head = merged[-k:], page[:k]
            # 경계의 두 줄(겹침 첫 줄 = 다음 장 맨 위, 겹침 끝 줄 = 앞 장 맨 아래)만 잘린 줄을 허용한다
            res = [_join(tail[i], head[i], allow_partial=(i == 0 or i == k - 1)) for i in range(k)]
            if all(x is not None for x in res):
                overlap, joined = k, res
                break
        if overlap:
            merged[len(merged) - overlap:] = joined
        merged.extend(page[overlap:])
    return merged


def _lines(text):
    return [line.rstrip() for line in (text or "").replace("\r\n", "\n").split("\n") if line.strip()]


def main(pages: list) -> dict:
    out = {"source_text": "", "consent_ui": "", "error_code": "", "source_type": "image"}
    parsed = []
    for raw in pages or []:
        d = _parse_json(raw)
        if not isinstance(d, dict):
            # 한 장이라도 결과가 깨지면(출력이 중간에 끊긴 경우 등) 원문이 빠질 수 있으니 실패로 본다
            out["error_code"] = "INTERNAL"
            return out
        parsed.append(d)
    if not parsed:
        out["error_code"] = "UNREADABLE"
        return out

    readable = [d for d in parsed if d.get("readable") is not False and (d.get("text") or "").strip()]
    if not readable:
        out["error_code"] = "UNREADABLE"
        return out
    # 여러 장 중 하나라도 약관·동의 화면이면 약관으로 본다
    if not any(d.get("is_policy") is not False for d in readable):
        out["error_code"] = "NOT_A_POLICY"
        return out

    items, seen = [], set()
    for d in readable:
        ui = d.get("consent_ui") or []
        if isinstance(ui, str):
            # LLM이 배열을 JSON 글자로 한 번 더 감싸 보낸 경우
            ui = _parse_json('{"ui": ' + ui + "}") or {}
            ui = ui.get("ui") or []
        if not isinstance(ui, list):
            continue
        for it in ui:
            if not isinstance(it, dict) or not str(it.get("label") or "").strip():
                continue
            label = str(it["label"]).strip()
            required = _tri(it.get("required"))
            # 여러 장에 같은 체크박스가 겹쳐 찍힌 경우 처음 것만 남긴다.
            # 이름이 같아도 필수·선택이 다르면 다른 체크박스다 (예: 필수/선택 "개인정보 수집 및 이용 동의")
            if (_key(label), required) in seen:
                continue
            seen.add((_key(label), required))
            items.append({
                "label": label,
                "required": required,
                "checked_by_default": _tri(it.get("checked_by_default")),
            })

    out["source_text"] = "\n".join(merge_pages([_lines(d.get("text")) for d in readable]))
    out["consent_ui"] = json.dumps(items, ensure_ascii=False) if items else ""
    return out
