# Dify 코드 노드: [4] 결과 조립  (T09)
# 입력 변수: judged    (String) ← [3] 신호등 판정 › judged
#            extracted (String) ← [3] 근거 검증 › extracted
#            llm_text  (String) ← [4] 요약 생성 › text   (LLM이 실패하면 빈 문자열이어도 됨)
# 출력 변수: result (String) → [4] 결과 합치기 → 끝,  assemble_report (String, 확인용. 끝 노드에는 연결하지 않음)
#
# docs/api.md 3절 형식의 최종 결과를 만든다.
# - 등급·규칙 ID·이유·안내 한 줄·근거·지표는 판정 결과 그대로 (LLM이 바꿀 수 없음)
# - LLM 문장(요약, 카드 제목, 꺼도 돼요 제목·설명, 동의 취소 방법)은 검사해서, 통과하지 못하면 규칙으로 만든 기본 문장을 쓴다
#   검사: 비었거나 / 글자 수 초과 (Figma 줄 폭 기준) / 법률 용어 (BANNED) / 판정·추출 결과에 없는 숫자 (환각 방지)
# - LLM이 아예 실패해도 결과는 항상 계약 형식으로 나온다 (기본 문장만으로 조립)
# data/scripts/build_mocks.py가 목업을 만들 때도 이 파일의 assemble()을 쓴다.
import json
import re
from datetime import datetime, timedelta, timezone

DISCLAIMER = "이 결과는 법률 자문이 아니에요. 약관은 바뀔 수 있으니 분석 날짜를 함께 확인해 주세요."

# 글자 수 상한 (공백 포함). Figma 줄 폭 기준 (2026-11-29 측정, docs/dify-nodes.md T09)
#   3줄 요약 245px, 예시 21자 / 카드 제목 302px, 예시 25자 / 꺼도 돼요 설명 250px, 예시 23자
MAX_LEN = {"summary": 22, "card_title": 25, "optional_title": 12, "optional_desc": 24, "withdraw_guide": 80}

# 법률 용어 → 바꿔 쓸 말. prompts/summary_prompt.md 표와 같아야 한다 (check_contract.py가 검사)
# 꺼도 돼요 '제목'은 디자인이 "제 3자 제공"처럼 동의 항목 이름을 쓰므로 검사하지 않는다.
BANNED = [
    ("제3자", "다른 회사"), ("제 3자", "다른 회사"), ("위탁", "맡겨요"), ("수탁", "맡은 업체"),
    ("국외 이전", "해외로 옮겨요"), ("국외로 이전", "해외로 옮겨요"), ("파기", "지워요"), ("보유", "보관"),
    ("정보주체", "나"), ("이용자", "나"), ("법정대리인", "보호자"), ("행태정보", "내가 본 기록"),
    ("수집·이용", "받아서 써요"), ("수집 및 이용", "받아서 써요"), ("고지", "알려요"), ("열람", "보기"),
    ("철회", "취소해요, 꺼요"), ("민감정보", "민감한 정보"), ("처리방침", "약관"),
]

# LLM 문장이 검사를 통과하지 못할 때 쓰는 카드 제목 (규칙 ID별). 확인 불가는 판정 결과의 고정 제목을 쓴다.
FALLBACK_TITLE = {
    "R-CI-01": "꼭 내야 하는 정보에 민감한 정보가 있어요",
    "R-CI-02": "위치정보를 꼭 내야 가입할 수 있어요",
    "R-CI-90": "필수 정보와 선택 정보를 나눠서 받아요",
    "R-PU-01": "꼭 동의해야 하는 목적에 광고가 있어요",
    "R-PU-90": "정보를 어디에 쓰는지 알려 줘요",
    "R-RE-02": "탈퇴해도 정보를 오래 보관해요",
    "R-RE-01": "탈퇴해도 일부 기록은 보관돼요",
    "R-RE-90": "탈퇴하면 정보를 바로 지워요",
    "R-TP-01": "광고 업체에 내 정보를 넘겨요",
    "R-TP-02": "다른 회사에 내 정보를 넘겨요",
    "R-TP-90": "다른 회사에 정보를 넘기지 않아요",
    "R-OS-01": "회사 일을 외부 업체에 맡겨요",
    "R-OS-90": "외부 업체에 일을 맡기지 않아요",
    "R-OT-01": "연락처나 위치가 해외로 옮겨져요",
    "R-OT-02": "일부 정보가 해외로 옮겨져요",
    "R-OT-03": "정보가 해외로 옮겨질 수 있어요",
    "R-OT-90": "정보를 해외로 옮기지 않아요",
    "R-AD-01": "광고 수신에 꼭 동의해야 해요",
    "R-AD-02": "광고를 받을지 고를 수 있어요",
    "R-AD-90": "광고를 보내지 않아요",
    "R-LO-01": "위치정보에 꼭 동의해야 해요",
    "R-LO-02": "위치정보를 왜 쓰는지 안 적혀 있어요",
    "R-LO-90": "위치정보는 꼭 내지 않아도 돼요",
    "R-CH-01": "만 14세 미만도 보호자 동의 없이 가입해요",
    "R-CH-90": "만 14세 미만은 보호자 확인을 거쳐요",
    "R-WD-01": "동의 취소는 고객센터로만 할 수 있어요",
    "R-WD-90": "앱에서 바로 동의를 끌 수 있어요",
}
FALLBACK_DESC = {
    "ads_marketing": "광고·이벤트 소식에 내 정보를 써요.",
    "third_party": "내 정보를 다른 회사에 넘겨요.",
    "location": "내 위치 정보를 써요.",
    "overseas_transfer": "내 정보를 해외로 옮겨요.",
    "collected_items": "정보를 더 받아요.",
    "purposes": "정보를 다른 목적에도 써요.",
}
FALLBACK_SUMMARY = "가입 전에 아래 카드를 하나씩 확인해 보세요"
CHANNEL_NAME = {"in_app": "앱 설정", "web": "웹사이트", "customer_center": "고객센터", "email": "이메일"}


def today_kst():
    return datetime.now(timezone(timedelta(hours=9))).strftime("%Y-%m-%d")


def parse_llm(text):
    """LLM 출력에서 JSON 객체를 꺼낸다. 코드 블록(```json)이나 앞뒤 설명이 붙어도 된다. 실패하면 {}"""
    if isinstance(text, dict):
        return text
    s = str(text or "")
    a, b = s.find("{"), s.rfind("}")
    if a < 0 or b <= a:
        return {}
    try:
        d = json.loads(s[a:b + 1])
    except ValueError:
        return {}
    return d if isinstance(d, dict) else {}


def known_numbers(*objs):
    """판정·추출 결과에 나오는 숫자 모음 (조항 번호 article은 빼고, "제10조"의 10이 "10년"을 통과시키지 않게)"""
    out = set()

    def walk(v):
        if isinstance(v, dict):
            for k, x in v.items():
                if k != "article":
                    walk(x)
        elif isinstance(v, list):
            for x in v:
                walk(x)
        elif isinstance(v, (str, int, float)) and not isinstance(v, bool):
            out.update(re.findall(r"\d+", str(v)))
    for o in objs:
        walk(o)
    return out


def problem(text, kind, known):
    """LLM 문장 검사. 문제가 없으면 None, 있으면 이유. known = known_numbers()"""
    if not isinstance(text, str) or not text.strip():
        return "비었음"
    t = text.strip()
    if len(t) > MAX_LEN[kind]:
        return f"{len(t)}자 > {MAX_LEN[kind]}자"
    if kind != "optional_title":
        for bad, _ in BANNED:
            if bad in t:
                return f"법률 용어 '{bad}'"
    for num in re.findall(r"\d+", t):
        if num not in known:
            return f"결과에 없는 숫자 '{num}'"
    return None


def _withdraw_fallback(methods):
    places = []
    for m in methods:
        d = str(m.get("detail") or "").strip() or CHANNEL_NAME.get(m.get("channel"), "")
        if d and d not in places:
            places.append(d)
    return ("이런 곳에서 동의를 끌 수 있어요: " + ", ".join(places)) if places else None


def assemble(extracted, judged, llm, analyzed_at=None):
    """(result dict, report dict). llm = parse_llm()의 결과 (빈 dict여도 됨)"""
    llm = llm if isinstance(llm, dict) else {}
    known = known_numbers(extracted, judged)
    report = {"llm_parsed": bool(llm), "fallback": []}

    def pick(value, kind, fallback, where):
        why = problem(value, kind, known)
        if why is None:
            return value.strip()
        report["fallback"].append({"where": where, "why": why, "llm": value if isinstance(value, str) else None})
        return fallback

    titles = llm.get("card_titles") if isinstance(llm.get("card_titles"), dict) else {}
    cards = []
    for c in judged["cards"]:
        if c["level"] == "unknown":
            title = c["title"]  # 확인 불가는 고정 문구 (n3_judge.UNKNOWN_TITLE)
        else:
            title = pick(titles.get(c["field"]), "card_title", FALLBACK_TITLE.get(c["rule_id"], c["field_label"]),
                         f"cards.{c['field']}")
        cards.append({"field": c["field"], "field_label": c["field_label"], "level": c["level"], "rule_id": c["rule_id"],
                      "title": title, "reason": c["reason"], "note": c["note"], "evidence": c["evidence"]})

    opt_llm = llm.get("optional") if isinstance(llm.get("optional"), dict) else {}
    opts = []
    for o in judged["optional_items"]:
        g = opt_llm.get(o["id"]) if isinstance(opt_llm.get(o["id"]), dict) else {}
        label = re.sub(r"^\((선택|필수)\)\s*", "", str(o["label"] or "")).strip()
        base_title = re.sub(r"\s*동의$", "", label) or label or "선택 항목"
        rel = o["related_fields"][0] if o["related_fields"] else ""
        opts.append({"id": o["id"], "label": o["label"], "level": o["level"], "related_fields": o["related_fields"],
                     "title": pick(g.get("title"), "optional_title", base_title, f"optional.{o['id']}.title"),
                     "desc": pick(g.get("desc"), "optional_desc", FALLBACK_DESC.get(rel, "체크하지 않아도 가입할 수 있어요."),
                                  f"optional.{o['id']}.desc")})

    action = judged.get("summary_action_line")
    need = 2 if action else 3
    spare = [c["title"] for c in cards if c["level"] != "unknown"] + [FALLBACK_SUMMARY]
    raw = llm.get("summary") if isinstance(llm.get("summary"), list) else []
    lines = []
    for i in range(need):
        fb = next((s for s in spare if s not in lines), FALLBACK_SUMMARY)
        lines.append(pick(raw[i] if i < len(raw) else None, "summary", fb, f"summary.{i + 1}"))
    if action:
        lines.append(action)

    wd = (extracted.get("fields") or {}).get("withdrawal") or {}
    guide = None
    if wd.get("found"):  # 약관에서 철회 방법을 못 찾았으면 LLM이 뭘 써도 null (앱이 "찾을 수 없어요"로 표시)
        guide = pick(llm.get("withdraw_guide"), "withdraw_guide", _withdraw_fallback(wd.get("methods") or []),
                     "withdraw_guide")

    result = {
        "schema_version": "1.0", "status": "ok", "analyzed_at": analyzed_at or today_kst(),
        "app_name": extracted.get("app_name"), "category": extracted.get("category") or "etc",
        "source_type": extracted.get("source_type") or "text",
        "overall": judged["overall"], "overall_rule_id": judged["overall_rule_id"],
        "summary": lines,
        "level_counts": judged["level_counts"], "shown_count": judged["shown_count"],
        "cards": cards,
        "optional_items": opts, "optional_count": judged["optional_count"],
        "withdraw_guide": guide,
        "metrics": judged["metrics"],
        "extracted": extracted,
        "disclaimer": DISCLAIMER,
    }
    return result, report


def main(judged: str, extracted: str, llm_text: str) -> dict:
    result, report = assemble(json.loads(extracted), json.loads(judged), parse_llm(llm_text))
    return {"result": json.dumps(result, ensure_ascii=False), "assemble_report": json.dumps(report, ensure_ascii=False)}
