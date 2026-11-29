# Dify 코드 노드: [3] 신호등 판정  (T08)
# 입력 변수: extracted (String) ← [3] 근거 검증 › extracted
# 출력 변수: judged (String, 판정 결과 JSON), error_code (String, 정상이면 "")
#
# prompts/rules.md 규칙표의 코드 버전. LLM을 쓰지 않는다 (신호등은 규칙으로만 정함).
# - 결과: 카드 목록, 종합 등급, 꺼도 돼요 항목, 지표 등 [4] 결과 조립에 필요한 값
# - 보여 줄 카드가 모두 확인 불가면 error_code = INSUFFICIENT_POLICY (rules.md 4절)
# - 로컬에서는 data/scripts/judge.py가 이 파일을 불러 쓴다 (test_judge.py, build_mocks.py, check_contract.py).
# - 규칙을 바꾸면 rules.md, rules_cases.json, 이 파일을 같은 커밋에서 고친다.
import json
import re

LEVEL_ORDER = {"danger": 0, "caution": 1, "normal": 2, "unknown": 3}

FIELD_ORDER = [
    "collected_items", "purposes", "retention", "third_party", "outsourcing",
    "overseas_transfer", "ads_marketing", "location", "children_under_14", "withdrawal",
]

FIELD_LABEL = {
    "collected_items": "수집 항목",
    "purposes": "수집 목적",
    "retention": "보유 기간",
    "third_party": "제3자 제공",
    "outsourcing": "처리 위탁",
    "overseas_transfer": "국외 이전",
    "ads_marketing": "맞춤형 광고 수신",
    "location": "위치 정보",
    "children_under_14": "만 14세 미만 아동",
    "withdrawal": "동의 철회 방법",
}

# 약관에서 찾지 못했을 때 카드 제목 (LLM을 쓰지 않음)
UNKNOWN_TITLE = {
    "collected_items": "어떤 정보를 받는지 약관에서 찾을 수 없어요",
    "purposes": "정보를 어디에 쓰는지 약관에서 찾을 수 없어요",
    "retention": "정보를 얼마나 보관하는지 약관에서 찾을 수 없어요",
    "third_party": "다른 회사에 주는지 약관에서 찾을 수 없어요",
    "outsourcing": "외부 업체에 맡기는지 약관에서 찾을 수 없어요",
    "overseas_transfer": "해외로 옮기는지 약관에서 찾을 수 없어요",
    "ads_marketing": "광고 수신 내용은 약관에서 찾을 수 없어요",
    "location": "위치정보 내용은 약관에서 찾을 수 없어요",
    "children_under_14": "만 14세 미만 가입 방법은 약관에서 찾을 수 없어요",
    "withdrawal": "동의를 취소하는 방법은 약관에서 찾을 수 없어요",
}

# 규칙 ID -> (등급, 판정 이유 문구). 문구는 근거 시트의 "왜 'OO'인가요?" 아래에 카드 제목 다음으로 붙는다.
RULES = {
    "R-CI-01": ("danger", "꼭 동의해야 하는 항목에 주민등록번호 같은 민감한 정보가 있으면 '위험'으로 분류돼요."),
    "R-CI-02": ("caution", "꼭 동의해야 하는 항목에 위치정보가 들어 있으면 '주의'로 분류돼요."),
    "R-CI-90": ("normal", "필수 정보와 선택 정보를 나눠서 받으면 '보통'으로 분류돼요."),
    "R-PU-01": ("caution", "꼭 동의해야 하는 목적에 광고가 섞여 있으면 '주의'로 분류돼요."),
    "R-PU-90": ("normal", "정보를 쓰는 목적이 항목마다 적혀 있으면 '보통'으로 분류돼요."),
    "R-RE-02": ("caution", "법으로 정한 기간보다 오래 보관하거나, 근거 없이 탈퇴 뒤에도 보관하면 '주의'로 분류돼요."),
    "R-RE-01": ("caution", "탈퇴한 뒤에도 정보를 일정 기간 보관한다고 적혀 있으면 '주의'로 분류돼요."),
    "R-RE-90": ("normal", "탈퇴하면 정보를 바로 파기한다고 적혀 있으면 '보통'으로 분류돼요."),
    "R-TP-01": ("danger", "광고·마케팅 목적으로 정보를 다른 회사에 제공하면 '위험'으로 분류돼요."),
    "R-TP-02": ("caution", "광고 목적이 아니어도 다른 회사에 정보를 제공하면 '주의'로 분류돼요."),
    "R-TP-90": ("normal", "다른 회사에 정보를 제공하지 않는다고 적혀 있으면 '보통'으로 분류돼요."),
    "R-OS-01": ("caution", "회사 일을 외부 업체에 맡기면서 정보를 함께 넘기면 '주의'로 분류돼요."),
    "R-OS-02": ("caution", "외부 업체에 맡길 수 있다고만 적혀 있고 어느 업체인지 적혀 있지 않으면 '주의'로 분류돼요."),
    "R-OS-90": ("normal", "외부 업체에 일을 맡기지 않는다고 적혀 있으면 '보통'으로 분류돼요."),
    "R-OT-01": ("danger", "연락처나 위치정보를 해외로 옮기면 '위험'으로 분류돼요."),
    "R-OT-02": ("caution", "정보를 해외 서버나 해외 회사로 옮기면 '주의'로 분류돼요."),
    "R-OT-03": ("caution", "해외로 옮길 수 있다고만 적혀 있고 어디로 옮기는지 적혀 있지 않으면 '주의'로 분류돼요."),
    "R-OT-90": ("normal", "정보를 해외로 옮기지 않는다고 적혀 있으면 '보통'으로 분류돼요."),
    "R-AD-01": ("danger", "광고를 받는 것이 꼭 동의해야 하는 항목에 들어 있으면 '위험'으로 분류돼요."),
    "R-AD-02": ("caution", "광고 수신이 선택 동의에 들어 있으면 '주의'로 분류돼요."),
    "R-AD-90": ("normal", "광고를 보내지 않는다고 적혀 있으면 '보통'으로 분류돼요."),
    "R-LO-01": ("caution", "위치정보를 꼭 동의해야 한다면 '주의'로 분류돼요."),
    "R-LO-02": ("caution", "위치정보를 왜 쓰는지 적혀 있지 않으면 '주의'로 분류돼요."),
    "R-LO-90": ("normal", "위치정보를 쓰지 않거나, 선택 동의이고 쓰는 곳이 분명하면 '보통'으로 분류돼요."),
    "R-CH-01": ("caution", "만 14세 미만도 가입할 수 있는데 보호자 동의 방법이 없으면 '주의'로 분류돼요."),
    "R-CH-90": ("normal", "만 14세 미만은 가입할 수 없거나 보호자 동의를 받는다고 적혀 있으면 '보통'으로 분류돼요."),
    "R-WD-01": ("caution", "앱이나 웹에서 바로 취소할 수 없고 고객센터로만 가능하면 '주의'로 분류돼요."),
    "R-WD-90": ("normal", "앱이나 웹에서 바로 동의를 취소할 수 있으면 '보통'으로 분류돼요."),
    "R-XX-00": ("unknown", "약관에서 이 내용을 찾을 수 없어서 판단하지 않았어요. 가입 화면에서 직접 확인해 보세요."),
}

NOTES = {
    "N-OPTIONAL": "이 항목은 선택 동의예요. 체크하지 않아도 가입할 수 있어요.",
    "N-REQUIRED": "이 항목은 필수 동의라 끌 수 없어요. 가입 전에 한 번 더 생각해 보세요.",
    "N-LEGAL": "이 항목은 끌 수 없어요. 법에서 정한 보관이라 선택 항목이 아니에요.",
    "N-EXCEPTION": "예외가 한 가지 있어요. 법령에 따라 요구되는 경우에는 정보가 제공될 수 있어요.",
}

# 법정 보존 기간 상한 (개월). 보관 대상 이름에 키워드가 있으면 적용.
# 출처: 전자상거래법 시행령 제6조 (표시·광고 6개월, 계약·청약철회 5년, 대금결제·재화공급 5년, 소비자 불만·분쟁 3년),
#       통신비밀보호법 시행령 제41조 (로그기록 등 통신사실확인자료 3개월)
LEGAL_MAX_MONTHS = [
    (r"표시|광고", 6),
    (r"계약|청약", 60),
    (r"결제|대금|재화|공급", 60),
    (r"불만|분쟁", 36),
    (r"접속\s*기록|로그|접속\s*로그|IP", 3),
]

CORE_FIELDS = ["purposes", "retention", "third_party", "outsourcing", "overseas_transfer", "children_under_14"]

# R-OT-03: 국외 이전 근거는 있는데 이전 대상이 비었을 때, 근거에 부정어가 있으면 "옮기지 않음"으로 본다
NEGATIONS = ["않", "없", "아니", "never", "not "]


def _list(v):
    """목록 값만 받고, 목록 안의 dict만 남긴다 (Dify에서 값이 비정상이어도 멈추지 않게)"""
    return [x for x in v if isinstance(x, dict)] if isinstance(v, list) else []


def _dict(v):
    return v if isinstance(v, dict) else {}


def _no_negation(f):
    """근거 문장이 있고, 어느 근거에도 부정어(않·없·아니·never·not)가 없는지 ("~할 수 있습니다"류)"""
    texts = [str(e.get("text") or "").lower() for e in _list(f.get("evidence"))]
    return bool(texts) and not any(n in t for t in texts for n in NEGATIONS)


def _legal_max(data_name):
    for pattern, months in LEGAL_MAX_MONTHS:
        if re.search(pattern, data_name or ""):
            return months
    return None


def judge_field(key, f):
    """한 항목의 (rule_id, note_id). 여러 규칙이 걸리면 더 나쁜 등급, 같은 등급이면 위에 적힌 규칙."""
    f = _dict(f)
    if not f.get("found"):
        return "R-XX-00", None

    if key == "collected_items":
        req = [i for i in _list(f.get("items")) if i.get("required") is True]
        if any(i.get("data_type") == "sensitive" for i in req):
            return "R-CI-01", "N-REQUIRED"
        if any(i.get("data_type") == "location" for i in req):
            return "R-CI-02", "N-REQUIRED"
        return "R-CI-90", None

    if key == "purposes":
        if any(i.get("purpose_type") in ("marketing", "ads") and i.get("required") is True for i in _list(f.get("items"))):
            return "R-PU-01", "N-REQUIRED"
        return "R-PU-90", None

    if key == "retention":
        after = [i for i in _list(f.get("items")) if i.get("after_withdrawal")]
        if not after:
            return "R-RE-90", None
        over = False
        for i in after:
            mx = _legal_max(i.get("data"))
            months = i.get("period_months")
            if i.get("legal_basis") is None:
                over = True
            elif mx is not None and (not isinstance(months, (int, float)) or months > mx):
                over = True
        return ("R-RE-02", None) if over else ("R-RE-01", "N-LEGAL")

    if key == "third_party":
        recips = _list(f.get("recipients"))
        ads = [r for r in recips if r.get("purpose_type") in ("ads", "marketing")]
        if ads:
            return "R-TP-01", _consent_note(ads)
        if recips or f.get("provides") is True:
            return "R-TP-02", _consent_note(recips)
        return "R-TP-90", "N-EXCEPTION" if f.get("has_legal_exception") else None

    if key == "outsourcing":
        if _list(f.get("contractors")):
            return "R-OS-01", None
        # 근거는 있는데 업체 목록이 비었음 (카카오: "일부를 외부에 위탁할 수 있습니다", 목록은 다른 페이지) → R-OT-03과 같은 방식
        if _no_negation(f):
            return "R-OS-02", None
        return "R-OS-90", None

    if key == "overseas_transfer":
        tr = _list(f.get("transfers"))
        hot = [t for t in tr if {"contact", "location"} & set(x for x in (t.get("data_types") or []) if isinstance(x, str))]
        if hot:
            return "R-OT-01", _consent_note(hot)
        if tr:
            return "R-OT-02", _consent_note(tr)
        # 근거는 있는데 이전 대상이 비었음: "옮기지 않습니다"면 보통, "옮길 수 있습니다"(조건부·링크로만 안내)면 주의
        if _no_negation(f):
            return "R-OT-03", None
        return "R-OT-90", None

    if key == "ads_marketing":
        parts = [_dict(f.get("personalized_ads")), _dict(f.get("marketing_messages"))]
        provided = [p for p in parts if p.get("provided") is True]
        if any(p.get("required") is True for p in provided):
            return "R-AD-01", "N-REQUIRED"
        if provided:
            return "R-AD-02", "N-OPTIONAL" if all(p.get("required") is False for p in provided) else None
        return "R-AD-90", None

    if key == "location":
        if f.get("collected") is True:
            if f.get("required") is True:
                return "R-LO-01", "N-REQUIRED"
            if not f.get("purpose"):
                return "R-LO-02", None
            return "R-LO-90", "N-OPTIONAL" if f.get("required") is False else None
        return "R-LO-90", None

    if key == "children_under_14":
        if f.get("accepts_children") is True and f.get("guardian_consent") is not True:
            return "R-CH-01", None
        return "R-CH-90", None

    if key == "withdrawal":
        ch = {m.get("channel") for m in _list(f.get("methods"))}
        if ch and not ({"in_app", "web"} & ch):
            return "R-WD-01", None
        return "R-WD-90", None

    raise KeyError(key)


def _consent_note(items):
    reqs = [i.get("required") for i in items]
    if reqs and all(r is False for r in reqs):
        return "N-OPTIONAL"
    if any(r is True for r in reqs):
        return "N-REQUIRED"
    return None


def _related(c):
    return [k for k in (c.get("related_fields") or []) if isinstance(k, str) and k in FIELD_ORDER]


def _has_optional_consent(key, consent_items):
    return any(c.get("required") is False and key in _related(c) for c in consent_items)


def is_shown(key, level, f, consent_items):
    """요약 탭에 카드로 보여줄지 (rules.md '카드 표시 규칙')."""
    if key in CORE_FIELDS:
        return True
    if key == "withdrawal":
        return False  # withdraw_guide로 따로 보여줌
    if key == "collected_items":
        return level in ("danger", "caution")  # 보통이면 비교 탭에서 보여줌
    # ads_marketing, location: 꺼도 돼요 탭에 나오면 요약에서는 숨김
    if not f.get("found"):
        return False
    if _has_optional_consent(key, consent_items):
        return level == "danger"
    return level in ("danger", "caution", "normal") and _is_active(key, f)


def _is_active(key, f):
    if key == "ads_marketing":
        return any(_dict(f.get(p)).get("provided") is True for p in ("personalized_ads", "marketing_messages"))
    if key == "location":
        return f.get("collected") is True
    return True


def overall_of(counts):
    if counts["danger"] >= 3:
        return "danger", "R-OV-01"
    if counts["danger"] >= 1 or counts["caution"] >= 1:
        return "caution", "R-OV-02"
    if counts["unknown"] >= 3:
        return "caution", "R-OV-04"
    return "normal", "R-OV-03"


def _count(r):
    c = r.get("count")
    return c if isinstance(c, int) and not isinstance(c, bool) and c > 0 else 1


def judge(extracted):
    fields = _dict(_dict(extracted).get("fields"))
    consent = _list(_dict(extracted).get("consent_items"))
    field_results = {}
    cards = []
    for key in FIELD_ORDER:
        f = _dict(fields.get(key))
        rule_id, note_id = judge_field(key, f)
        level, reason = RULES[rule_id]
        field_results[key] = {"level": level, "rule_id": rule_id}
        if is_shown(key, level, f, consent):
            cards.append({
                "field": key,
                "field_label": FIELD_LABEL[key],
                "level": level,
                "rule_id": rule_id,
                "reason": reason,
                "note": NOTES[note_id] if note_id else None,
                "evidence": [{"text": e.get("text") or "", "article": e.get("article")} for e in _list(f.get("evidence"))
                             if e.get("verified", True)],
                "title": UNKNOWN_TITLE[key] if level == "unknown" else None,  # 나머지는 T09(LLM)가 채움
            })
    cards.sort(key=lambda c: (LEVEL_ORDER[c["level"]], FIELD_ORDER.index(c["field"])))

    counts = {lv: sum(1 for c in cards if c["level"] == lv) for lv in LEVEL_ORDER}
    if all(c["level"] == "unknown" for c in cards):
        return {"status": "error", "error_code": "INSUFFICIENT_POLICY"}
    overall, overall_rule = overall_of(counts)

    optional_items = []
    for c in consent:
        if c.get("required") is not False:
            continue
        rel = _related(c)
        lvls = [field_results[k]["level"] for k in rel if field_results[k]["level"] != "unknown"]
        level = min(lvls, key=lambda x: LEVEL_ORDER[x]) if lvls else "normal"
        optional_items.append({"id": c.get("id"), "label": c.get("label"), "level": level, "related_fields": rel,
                               "title": None, "desc": None})  # title/desc는 T09가 채움

    metrics = {
        "collected_item_count": len(_list(_dict(fields.get("collected_items")).get("items"))),
        "third_party_count": sum(_count(r) for r in _list(_dict(fields.get("third_party")).get("recipients"))),
    }
    return {
        "status": "ok",
        "overall": overall,
        "overall_rule_id": overall_rule,
        "level_counts": counts,
        "shown_count": len(cards),
        "cards": cards,
        "field_results": field_results,
        "optional_items": optional_items,
        "optional_count": len(optional_items),
        "summary_action_line": (f"선택 항목 {len(optional_items)}개는 꺼도 가입할 수 있어요"
                                if optional_items else None),
        "metrics": metrics,
    }


def main(extracted: str) -> dict:
    try:
        r = judge(json.loads(extracted))
    except Exception:
        return {"judged": "", "error_code": "JUDGE_FAILED"}  # [4] 에러 응답에서 INTERNAL로 바뀜
    if r["status"] != "ok":
        return {"judged": "", "error_code": r["error_code"]}
    return {"judged": json.dumps(r, ensure_ascii=False), "error_code": ""}
