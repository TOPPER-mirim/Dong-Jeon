# Dify 코드 노드: [2] 추출 정리  (재시도 갈래의 [2] 추출 정리 - 재시도 도 같은 코드)
# 입력 변수: llm_text    (String) ← [2] 항목 추출 LLM 노드의 text
#            app_name    (String) ← 시작 app_name
#            source_type (String) ← [1] 입력 검사 source_type
#            consent_ui  (String) ← [1] 입력 검사 consent_ui (이미지 입력일 때만 값이 있음)
# 출력 변수: extracted (String, prompts/schema.json 형식 JSON), error_code (String), retry_hint (String)
#
# LLM 출력을 파싱한 뒤 prompts/schema.json에 맞게 다듬는다. JSON으로 읽히기만 하면 결과는 항상 스키마를 통과한다.
#   - 빠진 항목은 "찾지 못함" 기본값으로 채운다
#   - 허용값이 아닌 값은 other/null로 바꾸고, 필수 칸이 빠진 원소는 버린다
#   - found가 true인데 근거가 없으면 값은 남기고 evidence []로 넘긴다. [3] 근거 검증이 원문에서 근거를 찾고, 못 찾으면 찾지 못함으로 내린다 (환각 방지)
#   - app_name·source_type은 입력값이 있으면 입력값을 쓴다 (LLM 값보다 우선)
#   - consent_ui(캡처 체크박스)가 있으면 consent_items의 label·required·순서는 consent_ui를 따른다
# JSON으로 읽을 수 없으면 error_code = EXTRACT_FAILED, retry_hint에 이유 (재시도 LLM에 전달)
import json
import re

FIELDS = ["collected_items", "purposes", "retention", "third_party", "outsourcing",
          "overseas_transfer", "ads_marketing", "location", "children_under_14", "withdrawal"]
ENUMS = {
    "data_type": ["identity", "contact", "location", "payment", "account", "device", "behavior", "media", "sensitive", "other"],
    "purpose_type": ["service", "marketing", "ads", "analytics", "legal", "other"],
    "task_type": ["delivery", "payment", "messaging", "customer_service", "infrastructure", "marketing", "analytics", "other"],
    "channel": ["in_app", "web", "customer_center", "email", "other"],
    "msg_channel": ["sms", "email", "push", "call", "other"],
}
CATEGORIES = ["sns", "shopping", "game", "study", "etc"]
SOURCE_TYPES = ["image", "video", "url", "text"]
# 프롬프트는 항목당 3개까지 요청하지만, 더 와도 올바른 근거는 5개까지 남긴다 (출력 길이만 막으면 됨)
MAX_EVIDENCE = 5

# 목록 칸의 원소 모양. "!"로 끝나면 필수 칸 (없거나 잘못되면 그 원소를 버림)
# str: 빈칸 아닌 글자 / str?: 글자 또는 null / tri: true·false·null / bool / int?: 정수 또는 null / int+: 1 이상 정수(선택 칸)
# enum:이름 / [str] / [enum:이름]
ITEM_SPECS = {
    ("collected_items", "items"): {"name": "str!", "data_type": "enum:data_type!", "required": "tri!"},
    ("purposes", "items"): {"purpose": "str!", "purpose_type": "enum:purpose_type!", "required": "tri!"},
    ("retention", "items"): {"data": "str!", "period_text": "str!", "period_months": "int?!", "after_withdrawal": "bool!",
                             "legal_basis": "str?!"},
    ("third_party", "recipients"): {"name": "str!", "count": "int+", "purpose": "str!", "purpose_type": "enum:purpose_type!",
                                    "data_items": "[str]!", "data_types": "[enum:data_type]!", "required": "tri!",
                                    "period_text": "str?"},
    ("outsourcing", "contractors"): {"name": "str!", "task": "str!", "task_type": "enum:task_type"},
    ("overseas_transfer", "transfers"): {"recipient": "str!", "country": "str?!", "data_items": "[str]!",
                                         "data_types": "[enum:data_type]!", "purpose": "str!",
                                         "purpose_type": "enum:purpose_type", "required": "tri!"},
    ("withdrawal", "methods"): {"channel": "enum:channel!", "detail": "str!"},
}
# 항목별 목록이 아닌 칸: (칸 이름, 형식, 기본값)
SCALARS = {
    "third_party": [("provides", "tri", None), ("has_legal_exception", "bool", False)],
    "location": [("collected", "tri", None), ("purpose", "str?", None), ("required", "tri", None)],
    "children_under_14": [("accepts_children", "tri", None), ("guardian_consent", "tri", None), ("method", "str?", None)],
}

_MISSING = object()


def _parse_json(s):
    s = (s or "").strip()
    m = re.search(r"```(?:json)?\s*(.*?)```", s, re.S)
    if m:
        s = m.group(1).strip()
    try:
        return json.loads(s)
    except ValueError:
        pass
    i, j = s.find("{"), s.rfind("}")
    if i != -1 and j > i:
        try:
            return json.loads(s[i:j + 1])
        except ValueError:
            return None
    return None


def _coerce(v, kind):
    """형식에 맞게 바꾼 값, 바꿀 수 없으면 _MISSING"""
    if kind == "str":
        return v.strip() if isinstance(v, str) and v.strip() else _MISSING
    if kind == "str?":
        if v is None:
            return None
        return v.strip() if isinstance(v, str) and v.strip() else None
    if kind == "tri":
        return v if isinstance(v, bool) else None
    if kind == "bool":
        return v if isinstance(v, bool) else _MISSING
    if kind in ("int?", "int+"):
        if isinstance(v, bool):
            return _MISSING
        if isinstance(v, (int, float)) and float(v).is_integer():
            n = int(v)
        elif isinstance(v, str) and v.strip().isdigit():
            n = int(v.strip())
        else:
            return None if kind == "int?" else _MISSING
        if kind == "int+" and n < 1:
            return _MISSING
        return n
    if kind.startswith("enum:"):
        allowed = ENUMS[kind[5:]]
        return v if v in allowed else "other"
    if kind.startswith("[") and kind.endswith("]"):
        inner = kind[1:-1]
        if not isinstance(v, list):
            return []
        out = []
        for x in v:
            c = _coerce(x, inner)
            if c is not _MISSING and c is not None and c not in out:
                out.append(c)
        return out
    return _MISSING


def _clean_item(it, spec):
    if not isinstance(it, dict):
        return None
    out = {}
    for key, kind in spec.items():
        required = kind.endswith("!")
        kind = kind.rstrip("!")
        if key not in it:
            if required and kind not in ("int?", "str?", "tri", "[str]", "[enum:data_type]") and not kind.startswith("enum:"):
                return None
            if not required:
                continue
            # 필수 칸이지만 비워도 뜻이 통하는 형식은 기본값으로 채운다
            out[key] = [] if kind.startswith("[") else ("other" if kind.startswith("enum:") else None)
            continue
        c = _coerce(it[key], kind)
        if c is _MISSING:
            if required:
                return None
            continue
        out[key] = c
    return out


def _clean_evidence(ev):
    out = []
    for e in ev if isinstance(ev, list) else []:
        if isinstance(e, str):
            e = {"text": e, "article": None}
        if not isinstance(e, dict) or not isinstance(e.get("text"), str) or not e["text"].strip():
            continue
        art = e.get("article")
        item = {"text": e["text"], "article": art.strip() if isinstance(art, str) and art.strip() else None}
        if item not in out:
            out.append(item)
    return out[:MAX_EVIDENCE]


def _default_field(name):
    f = {"found": False, "evidence": []}
    for (fname, key) in ITEM_SPECS:
        if fname == name:
            f[key] = []
    for key, _, default in SCALARS.get(name, []):
        f[key] = default
    if name == "ads_marketing":
        f["personalized_ads"] = {"provided": None, "required": None}
        f["marketing_messages"] = {"provided": None, "required": None, "channels": []}
    return f


def _clean_field(name, raw):
    f = _default_field(name)
    if not isinstance(raw, dict):
        return f
    for (fname, key), spec in ITEM_SPECS.items():
        if fname == name and isinstance(raw.get(key), list):
            f[key] = [c for c in (_clean_item(x, spec) for x in raw[key]) if c is not None]
    for key, kind, default in SCALARS.get(name, []):
        if key in raw:
            c = _coerce(raw[key], kind)
            f[key] = default if c is _MISSING else c
    if name == "ads_marketing":
        for key in ("personalized_ads", "marketing_messages"):
            sub = raw.get(key) if isinstance(raw.get(key), dict) else {}
            f[key]["provided"] = _coerce(sub.get("provided"), "tri")
            f[key]["required"] = _coerce(sub.get("required"), "tri")
        msgs = raw.get("marketing_messages") if isinstance(raw.get("marketing_messages"), dict) else {}
        f["marketing_messages"]["channels"] = _coerce(msgs.get("channels"), "[enum:msg_channel]")
    evidence = _clean_evidence(raw.get("evidence"))
    if raw.get("found") is True:
        # 근거를 빠뜨렸어도(evidence []) 값은 남겨 둔다. [3] 근거 검증이 원문에서 근거 문장을 찾아 채우고,
        # 못 찾으면 그때 찾지 못함으로 내린다 (무신사 2026-11-30: LLM이 제3자 제공 근거만 빠뜨림)
        f["found"] = True
        f["evidence"] = evidence
    else:
        # found false면 근거·값을 비운다 (LLM이 값만 채워 둔 경우 판정이 엇갈리지 않게)
        return _default_field(name)
    return f


def _key(s):
    return " ".join(str(s).split())


def _consent_items(llm_items, consent_ui):
    llm_items = [x for x in (llm_items if isinstance(llm_items, list) else []) if isinstance(x, dict)]

    def related(x):
        rf = x.get("related_fields")
        if not isinstance(rf, list):
            return []
        out = []
        for k in rf:
            if isinstance(k, str) and k in FIELDS and k not in out:
                out.append(k)
        return out

    out = []
    if consent_ui:
        # 캡처에서 읽은 체크박스가 기준. LLM 결과에서는 related_fields만 이름(+필수 여부)으로 찾아 쓴다
        for ui in consent_ui:
            label = _key(ui.get("label", ""))
            req = ui.get("required")
            match = next((x for x in llm_items if _key(x.get("label", "")) == label and x.get("required") == req), None) \
                or next((x for x in llm_items if _key(x.get("label", "")) == label), None)
            out.append({
                "label": ui["label"],
                # 필수/선택 표시를 못 읽었으면 "필수"로 둔다 (꺼도 된다고 잘못 안내하지 않도록)
                "required": req if isinstance(req, bool) else True,
                "checked_by_default": ui.get("checked_by_default") if isinstance(ui.get("checked_by_default"), bool) else None,
                "related_fields": related(match) if match else [],
            })
    else:
        for x in llm_items:
            if not isinstance(x.get("label"), str) or not x["label"].strip():
                continue
            out.append({
                "label": x["label"].strip(),
                "required": x["required"] if isinstance(x.get("required"), bool) else True,
                "checked_by_default": x["checked_by_default"] if isinstance(x.get("checked_by_default"), bool) else None,
                "related_fields": related(x),
            })
    for i, x in enumerate(out, 1):
        x["id"] = f"c{i}"
    return [{"id": x["id"], **{k: x[k] for k in ("label", "required", "checked_by_default", "related_fields")}} for x in out]


def clean(d, app_name="", source_type="", consent_ui=None):
    fields = d.get("fields") if isinstance(d.get("fields"), dict) else {}
    name = (app_name or "").strip() or (d["app_name"].strip() if isinstance(d.get("app_name"), str) and d["app_name"].strip() else None)
    st = source_type if source_type in SOURCE_TYPES else (d.get("source_type") if d.get("source_type") in SOURCE_TYPES else "text")
    return {
        "schema_version": "1.0",
        "app_name": name,
        "category": d.get("category") if d.get("category") in CATEGORIES else "etc",
        "source_type": st,
        "fields": {k: _clean_field(k, fields.get(k)) for k in FIELDS},
        "consent_items": _consent_items(d.get("consent_items"), consent_ui),
    }


def main(llm_text: str, app_name: str, source_type: str, consent_ui: str) -> dict:
    out = {"extracted": "", "error_code": "", "retry_hint": ""}
    d = _parse_json(llm_text)
    if not isinstance(d, dict):
        out["error_code"] = "EXTRACT_FAILED"
        tail = (llm_text or "").strip()[-40:]
        out["retry_hint"] = ("출력이 JSON이 아니거나 중간에 끊겼다 (마지막 부분: " + tail + ")") if tail else "출력이 비어 있었다"
        return out
    if not isinstance(d.get("fields"), dict):
        out["error_code"] = "EXTRACT_FAILED"
        out["retry_hint"] = "JSON에 fields 칸이 없었다. 출력 틀의 키를 그대로 써야 한다"
        return out
    ui = _parse_json('{"ui": ' + consent_ui + "}") if (consent_ui or "").strip() else None
    ui = [x for x in (ui or {}).get("ui") or [] if isinstance(x, dict) and str(x.get("label") or "").strip()]
    out["extracted"] = json.dumps(clean(d, app_name, source_type, ui), ensure_ascii=False)
    return out
