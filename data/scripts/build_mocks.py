"""docs/mock/*.json 을 만든다. 판정 부분은 judge.py를 실제로 돌리고,
LLM이 만들 문장(카드 제목, 요약, 꺼도 돼요 설명)만 아래에 고정값으로 넣는다.
규칙이나 형식을 바꾸면 다시 실행: python data/scripts/build_mocks.py
"""
import copy
import json
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.dirname(__file__))
import judge  # noqa: E402

DISCLAIMER = "이 결과는 법률 자문이 아니에요. 약관은 바뀔 수 있으니 분석 날짜를 함께 확인해 주세요."


def assemble(extracted, judged, analyzed_at, llm):
    """T09 조립 노드가 할 일. llm = LLM이 만든 문장들."""
    cards = []
    for c in judged["cards"]:
        cards.append({
            "field": c["field"], "field_label": c["field_label"], "level": c["level"], "rule_id": c["rule_id"],
            "title": c["title"] or llm["card_titles"][c["field"]],
            "reason": c["reason"], "note": c["note"], "evidence": c["evidence"],
        })
    opts = [{**{k: o[k] for k in ("id", "label", "level", "related_fields")}, **llm["optional"][o["id"]]}
            for o in judged["optional_items"]]
    summary = llm["summary_lines"][:2] + [judged["summary_action_line"]] if judged["summary_action_line"] \
        else llm["summary_lines"][:3]
    return {
        "schema_version": "1.0", "status": "ok", "analyzed_at": analyzed_at,
        "app_name": extracted["app_name"], "category": extracted["category"], "source_type": extracted["source_type"],
        "overall": judged["overall"], "overall_rule_id": judged["overall_rule_id"],
        "summary": summary,
        "level_counts": judged["level_counts"], "shown_count": judged["shown_count"],
        "cards": cards,
        "optional_items": opts, "optional_count": judged["optional_count"],
        "withdraw_guide": llm.get("withdraw_guide"),
        "metrics": judged["metrics"],
        "extracted": extracted,
        "disclaimer": DISCLAIMER,
    }


def main():
    out = os.path.join(ROOT, "docs", "mock")
    os.makedirs(out, exist_ok=True)

    # 1) 정상: OO마켓 (디자인 요약 탭·꺼도 돼요·비교 탭과 같은 값)
    ex = json.load(open(os.path.join(ROOT, "prompts", "examples", "oomarket_filled.json"), encoding="utf-8"))
    ex["source_type"] = "image"
    llm = {
        "summary_lines": ["연락처·위치를 광고 업체 3곳과 공유해요", "결제 기록은 탈퇴 후에도 5년 보관돼요"],
        "card_titles": {
            "third_party": "연락처·위치 정보가 광고 업체 3곳에 제공돼요",
            "overseas_transfer": "일부 정보가 해외 서버로 옮겨져요",
            "retention": "탈퇴해도 결제 기록은 5년 보관돼요",
            "outsourcing": "배송 업무를 외부 업체에 맡겨요",
            "purposes": "수집 목적을 항목마다 분명히 알려줘요",
        },
        "optional": {
            "c4": {"title": "마케팅 정보 수신", "desc": "할인·이벤트 소식을 문자나 알림으로 받아요."},
            "c5": {"title": "맞춤형 광고 활용", "desc": "내 구매 기록으로 광고를 골라 보여줘요."},
            "c6": {"title": "제 3자 제공", "desc": "연락처·위치 정보를 광고 업체 3곳에 줘요."},
            "c7": {"title": "위치 기반 서비스", "desc": "내 주변 매장을 안내하려고 위치를 써요."},
        },
        "withdraw_guide": "앱의 설정 > 개인정보 > 동의 관리에서 언제든 끌 수 있어요. 고객센터(1588-0000)에 요청해도 돼요.",
    }
    ok = assemble(ex, judge.judge(ex), "2026-11-27", llm)
    json.dump(ok, open(os.path.join(out, "result_ok.json"), "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent=2)

    # 2) 확인 불가가 많은 경우: 짧은 학습 앱 처리방침 (텍스트 입력)
    ex2 = copy.deepcopy(ex)
    ex2.update({"app_name": "△△스터디", "category": "study", "source_type": "text"})
    f = ex2["fields"]
    f["collected_items"] = {"found": True, "evidence": [{"text": "회사는 이름, 이메일, 학년을 수집합니다.", "article": None}],
                            "items": [{"name": "이름", "data_type": "identity", "required": True},
                                      {"name": "이메일", "data_type": "contact", "required": True},
                                      {"name": "학년", "data_type": "identity", "required": True}]}
    f["purposes"] = {"found": True, "evidence": [{"text": "수집한 정보는 학습 기록 관리에만 사용합니다.", "article": None}],
                     "items": [{"purpose": "학습 기록 관리", "purpose_type": "service", "required": True}]}
    f["retention"] = {"found": True, "evidence": [{"text": "회원 탈퇴 시 개인정보를 즉시 파기합니다.", "article": None}],
                      "items": [{"data": "개인정보", "period_text": "탈퇴 시 즉시 파기", "period_months": 0,
                                 "after_withdrawal": False, "legal_basis": None}]}
    for k in ("third_party", "outsourcing", "overseas_transfer", "children_under_14", "withdrawal"):
        f[k]["found"] = False
        f[k]["evidence"] = []
    f["third_party"].update({"provides": None, "has_legal_exception": False, "recipients": []})
    f["outsourcing"]["contractors"] = []
    f["overseas_transfer"]["transfers"] = []
    f["withdrawal"]["methods"] = []
    f["ads_marketing"] = {"found": False, "evidence": [], "personalized_ads": {"provided": None, "required": None},
                          "marketing_messages": {"provided": None, "required": None}}
    f["location"] = {"found": False, "evidence": [], "collected": None, "purpose": None, "required": None}
    ex2["consent_items"] = [{"id": "c1", "label": "개인정보 수집·이용 동의", "required": True, "checked_by_default": None,
                             "related_fields": ["collected_items", "purposes", "retention"]}]
    llm2 = {
        "summary_lines": ["이름·이메일·학년만 받아요", "탈퇴하면 정보를 바로 지워요",
                          "다른 회사에 주는지는 약관에 적혀 있지 않아요"],
        "card_titles": {"purposes": "학습 기록 관리에만 정보를 써요", "retention": "탈퇴하면 정보를 바로 지워요"},
        "optional": {},
        "withdraw_guide": None,
    }
    unk = assemble(ex2, judge.judge(ex2), "2026-11-27", llm2)
    json.dump(unk, open(os.path.join(out, "result_unknown.json"), "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent=2)

    # 3) 에러
    err = {"schema_version": "1.0", "status": "error",
           "error": {"code": "NOT_A_POLICY", "message": "약관이나 동의 화면을 찾지 못했어요. 가입 동의 화면이 보이게 다시 캡처해 주세요."}}
    json.dump(err, open(os.path.join(out, "result_error.json"), "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent=2)
    print("docs/mock/ 생성 완료")


if __name__ == "__main__":
    main()
