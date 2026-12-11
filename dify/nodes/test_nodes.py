"""dify/nodes/*.py 코드 노드 테스트. 레포 루트에서: python dify/nodes/test_nodes.py
Dify에 붙여 넣기 전에, 그리고 노드 코드를 고친 뒤에 실행한다.
"""
import importlib.util
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, f"{name}.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


text_n, url_n, img_n = load("n1_text"), load("n1_url_clean"), load("n1_image_parse")
video_n, empty_n, check_n, err_n = load("n1_video"), load("n1_empty"), load("n1_check"), load("n4_error")

policy = open(os.path.join(ROOT, "prompts", "examples", "oomarket_policy.txt"), encoding="utf-8").read()
filled = json.load(open(os.path.join(ROOT, "prompts", "examples", "oomarket_filled.json"), encoding="utf-8"))
evidence = [ev["text"] for f in filled["fields"].values() for ev in f["evidence"]]

results = []


def case(name, cond):
    results.append((name, bool(cond)))


def run(branch_out):
    """갈래 출력 → [1] 입력 검사 (Dify의 변수 집계 → 검사 흐름과 같음)"""
    return check_n.main(**branch_out)


# --- 텍스트 ---
r = run(text_n.main(policy))
case("텍스트: OO마켓 약관 통과", r["error_code"] == "" and r["source_type"] == "text")
missing = [e for e in evidence if e not in r["source_text"]]
case(f"텍스트: 근거 문장 {len(evidence)}개가 정규화 후에도 원문에 그대로 있음", not missing)
r = run(text_n.main("오늘 급식 메뉴는 김치볶음밥이에요. 내일은 카레예요." * 10))
case("텍스트: 약관 아님 → NOT_A_POLICY", r["error_code"] == "NOT_A_POLICY")
# 실제 사례 (2026-11-29 CapCut URL): 한국어 요청 정보 없이 받으면 영어(미국) 처리방침이 옴
en_policy = ("CapCut US Privacy Policy\nThis Privacy Policy explains how we collect, use, share, and otherwise process the "
             "personal information of US users. We may share information with third parties with your consent. "
             "We retain information for as long as necessary to provide the Services. You can opt out of marketing emails.")
r = run(text_n.main(en_policy))
case("텍스트: 영어 처리방침도 약관으로 통과", r["error_code"] == "")
r = run(text_n.main("The weather today is sunny with a high of 20 degrees. Tomorrow will be cloudy. " * 5))
case("텍스트: 영어 일반 글은 NOT_A_POLICY", r["error_code"] == "NOT_A_POLICY")
r = run(text_n.main("   \n\n  "))
case("텍스트: 공백만 → EMPTY_INPUT", r["error_code"] == "EMPTY_INPUT")
case("정규화: CRLF·빈 줄·NBSP·폭 없는 공백·줄끝 공백",
     check_n.normalize("﻿가\r\n\r\n\r\n\r\n나 다​  \n") == "가\n\n나 다")
r = run(text_n.main("개인정보 수집 이용 동의 " * 5000))
case("텍스트: 너무 김 → TOO_LONG", r["error_code"] == "TOO_LONG")

# --- URL ---
html = ("<html><head><title>t</title><style>p{color:red}</style><script>var a='개인정보';</script></head><body>"
        "<nav>메뉴</nav>"
        + "".join(f"<p>{line}</p>" if line.strip() else "<br/>" for line in policy.split("\n"))
        + "<table><tr><th>항목</th><th>기간</th></tr><tr><td>결제 기록</td><td>5년</td></tr></table>"
        + "</body></html>")
u = url_n.main(html, 200)
r = run(u)
case("URL: HTML에서 본문 추출 후 통과", r["error_code"] == "" and r["source_type"] == "url")
case("URL: script·style 내용 제외", "var a" not in u["source_text"] and "color:red" not in u["source_text"])
case("URL: 표 칸 구분 유지", "결제 기록 | 5년" in u["source_text"])
missing = [e for e in evidence if e not in r["source_text"]]
case("URL: 근거 문장이 HTML 변환 후에도 원문에 그대로 있음", not missing)
case("URL: &amp; 등 엔티티 복원", "A & B" in url_n.html_to_text("<p>A &amp; B</p>"))
case("URL: 404 → FETCH_FAILED", run(url_n.main("<p>Not found</p>", 404))["error_code"] == "FETCH_FAILED")
case("URL: 상태 코드 문자열도 처리", url_n.main(html, "200")["error_code"] == "")
spa = "<html><body><div id='root'></div><script src='/app.js'></script><noscript>자바스크립트를 켜 주세요</noscript></body></html>"
case("URL: JS로 그리는 빈 페이지 → FETCH_FAILED", run(url_n.main(spa, 200))["error_code"] == "FETCH_FAILED")

# --- 이미지 ---
e1 = {
    "is_policy": True, "readable": True,
    "text": "전체 동의\n(필수) 서비스 이용약관 동의\n(필수) 개인정보 수집·이용 동의\n(선택) 마케팅 정보 수신 동의",
    "consent_ui": [{"label": "서비스 이용약관 동의", "required": True, "checked_by_default": True},
                   {"label": "마케팅 정보 수신 동의", "required": False, "checked_by_default": None},
                   {"label": "  ", "required": True}],
    "has_agree_all": True,
}
raw = json.dumps(e1, ensure_ascii=False)


def page(text, **kw):
    return json.dumps({"is_policy": True, "readable": True, "text": text, "consent_ui": [], **kw}, ensure_ascii=False)


# 한 장 (반복 노드 출력은 항상 배열)
for label, llm in [("그대로", raw), ("```json 감쌈", f"```json\n{raw}\n```"), ("앞뒤 설명 문장", f"결과입니다.\n{raw}\n이상입니다.")]:
    r = run(img_n.main([llm]))
    case(f"이미지 1장: JSON {label} → 통과", r["error_code"] == "" and r["source_type"] == "image")
ui = json.loads(run(img_n.main([raw]))["consent_ui"])
case("이미지 1장: 빈 label 제거, 필드 3개", len(ui) == 2 and set(ui[0]) == {"label", "required", "checked_by_default"})
case("이미지 1장: 짧은 동의 화면도 키워드 검사 없이 통과", run(img_n.main([raw]))["source_text"].startswith("전체 동의"))
case("이미지: readable false → UNREADABLE", run(img_n.main(['{"readable": false, "is_policy": true, "text": ""}']))["error_code"] == "UNREADABLE")
case("이미지: is_policy false → NOT_A_POLICY", run(img_n.main(['{"readable": true, "is_policy": false, "text": "게임 화면"}']))["error_code"] == "NOT_A_POLICY")
case("이미지: JSON 아님 → INTERNAL", run(img_n.main(["죄송합니다, 읽을 수 없습니다"]))["error_code"] == "INTERNAL")
case("이미지: 빈 배열 → UNREADABLE", run(img_n.main([]))["error_code"] == "UNREADABLE")
case("이미지: 체크박스 없으면 consent_ui 빈 문자열", run(img_n.main([page("제1조 개인정보")]))["consent_ui"] == "")

# 여러 장: OO마켓 처리방침을 스크롤하며 찍은 것처럼 만든다
#  - 모든 장 위에 앱 상단 제목, 아래에 가입 버튼이 고정으로 찍힘
#  - 장마다 앞 장의 마지막 3줄이 다시 찍힘
#  - 앞 장 맨 아래 줄은 잘려서 앞부분만 보이고, 다음 장 맨 위 줄은 잘려서 뒷부분만 보임
HEADER, FOOTER = "← 개인정보 처리방침 보기", "동의하고 가입하기"
L = [x for x in policy.split("\n") if x.strip()]
SIZE, OVER = 12, 3
pages, s = [], 0
while s < len(L):
    win = list(L[s:s + SIZE])
    if s > 0 and len(win[0]) > 20:
        win[0] = win[0][len(win[0]) // 3:]          # 위가 잘린 줄: 뒷부분만
    if s + SIZE < len(L) and len(win[-1]) > 20:
        win[-1] = win[-1][: len(win[-1]) * 2 // 3]  # 아래가 잘린 줄: 앞부분만
    pages.append(page("\n".join([HEADER] + win + [FOOTER])))
    if s + SIZE >= len(L):
        break
    s += SIZE - OVER
r = run(img_n.main(pages))
merged = r["source_text"].split("\n")
case(f"이미지 {len(pages)}장: 이어 붙인 결과가 원문 줄과 정확히 같음 (머리말·꼬리말 1번씩)", merged == [HEADER] + L + [FOOTER])
missing = [e for e in evidence if e not in r["source_text"]]
case("이미지 여러 장: 근거 문장이 이어 붙인 원문에 그대로 있음", not missing)
case("이미지 여러 장: 겹친 줄이 두 번 나오지 않음", len(merged) == len(set(merged)))

# 실제 사례 (2026-11-28 CapCut 캡처): LLM이 화면의 여러 줄을 문단 한 줄로 합쳐 적어서,
# 장 경계가 문단 중간에 걸리면 앞 장 끝 줄 = 문단 앞부분, 다음 장 첫 줄 = 문단 중간~끝 이 된다
para_a = ("• 다른 플랫폼에 표시되는 광고를 통해 서비스 홍보를 지원하는 광고 및 측정 파트너와 협력합니다"
          "(이 중 일부는 다른 웹사이트, 앱 및 서비스에서의 이용자 활동을 기반으로 할")
para_b = ("른 웹사이트, 앱 및 서비스에서의 이용자 활동을 기반으로 할 수 있습니다). "
          "이러한 파트너는 당사가 당사 광고 캠페인의 효과를 측정하는 데 도움을 줄 수도 있습니다.")
full = ("• 다른 플랫폼에 표시되는 광고를 통해 서비스 홍보를 지원하는 광고 및 측정 파트너와 협력합니다"
        "(이 중 일부는 다른 웹사이트, 앱 및 서비스에서의 이용자 활동을 기반으로 할 수 있습니다). "
        "이러한 파트너는 당사가 당사 광고 캠페인의 효과를 측정하는 데 도움을 줄 수도 있습니다.")
r = run(img_n.main([page("CapCut 개인정보 처리방침\n3. 정보 공유 방법\n" + para_a),
                    page(para_b + "\n당사 기업 그룹\n당사는 계열사와 정보를 공유할 수 있습니다.")]))
case("이미지 여러 장: 문단 중간에서 장이 나뉘어도 겹친 글자를 지우고 한 문단으로 이음",
     r["source_text"].split("\n") == ["CapCut 개인정보 처리방침", "3. 정보 공유 방법", full, "당사 기업 그룹",
                                      "당사는 계열사와 정보를 공유할 수 있습니다."])
# 실제 사례 (2026-11-29 CapCut 10장): 같은 줄을 장마다 띄어쓰기만 다르게 옮겨 적음 ("자격 증명" / "자격증명")
acc_a = "계정 정보. 이러한 정보에는 예를 들어 생년월일, 로그인 자격 증명, 전화번호 및 이용자 프로필에 공개하기로 선택한 기타"
acc_b = "계정 정보. 이러한 정보에는 예를 들어 생년월일, 로그인 자격증명, 전화번호 및 이용자 프로필에 공개하기로 선택한 기타 정보가 포함될 수 있습니다."
r = run(img_n.main([page("1. 당사가 수집하는 정보\n이용자가 제공하는 정보\n" + acc_a),
                    page("이용자가 제공하는 정보\n" + acc_b + "\n이용자 콘텐츠. 당사는 콘텐츠를 수집할 수 있습니다.")]))
case("이미지 여러 장: 장마다 띄어쓰기만 다르게 옮겨 적은 줄도 같은 줄로 보고 한 번만 남김",
     r["source_text"].split("\n") == ["1. 당사가 수집하는 정보", "이용자가 제공하는 정보", acc_b,
                                      "이용자 콘텐츠. 당사는 콘텐츠를 수집할 수 있습니다."])
r = run(img_n.main([page("제3조 수집 항목\n회사는 이용자의 이름과 휴대 전화번호를 수집하고"),
                    page("이름과 휴대전화번호를 수집하고 보관합니다.\n제4조 보유 기간")]))
case("이미지 여러 장: 문단 중간에서 나뉜 줄도 띄어쓰기 차이를 무시하고 이음",
     r["source_text"].split("\n") == ["제3조 수집 항목", "회사는 이용자의 이름과 휴대 전화번호를 수집하고 보관합니다.", "제4조 보유 기간"])
case("이미지 여러 장: 겹친 글자가 9자 이하면 우연일 수 있어 잇지 않음",
     len(run(img_n.main([page("제1조 개인정보를 수집합니다"), page("수집합니다 그리고 보관합니다")]))["source_text"].split("\n")) == 2)

# 실제 사례 (2026-12-09 ChatGPT 처리방침 녹화 장면): 다음 장이 같은 문단을 한 줄로 합쳐 적고, 위에 고정 제목("OpenAI")이 끼고,
# 흐린 글자를 잘못 읽음("이 버전의" → "이 머신의"). 줄끼리는 안 맞아서 문단이 두 번 들어갔었다
g1 = ("OpenAI\n한국 개인정보 처리방침\n"
      "유럽 경제 지역, 영국, 스위스에 거주하는 개인은 이 버전의 개인정보 처리방침을 읽어보시기 바랍니다.\n"
      "OpenAI의 미션은 범용 인공지능이 모두에게 혜택을 주도록 하는 것입니다.\n"
      "OpenAI 및 그 계열사(이하 “OpenAI”, “당사”")
g2 = ("OpenAI\n는 이 머신의 개인정보 처리방침을 읽어보시기 바랍니다.\n"
      "OpenAI의 미션은 범용 인공지능이 모두에게 혜택을 주도록 하는 것입니다. OpenAI 및 그 계열사(이하 “OpenAI”, “당사” "
      "또는 “우리”)는 개인정보를 존중합니다.\n1. 수집하는 개인정보\n계정 정보: 성명, 연락처, 생년월일을 수집합니다.")
st = run(img_n.main([page(g1), page(g2)]))["source_text"]
case("이미지 여러 장: 줄바꿈이 다르고 고정 제목·잘못 읽은 조각이 끼어도 문단을 한 번만 남김 (2026-12-09 녹화)",
     st.count("미션은") == 1 and st.count("계열사") == 1 and "머신" not in st and "이 버전의 개인정보" in st
     and st.endswith("계정 정보: 성명, 연락처, 생년월일을 수집합니다.") and st.count("OpenAI\n") == 1)
same = "회사는 관계 법령에 따라 보존할 필요가 있는 경우 해당 기간 동안 개인정보를 보관합니다."
far = [page("제1조 목적\n" + same + "\n" + "\n".join(f"제1조 {i}항 회사는 서비스 제공을 위하여 필요한 내용을 정합니다." for i in range(8))),
       page("\n".join(f"제5조 {i}항 이용자는 언제든지 동의를 철회할 수 있으며 회사는 지체 없이 처리합니다." for i in range(8)) + "\n" + same)]
st = run(img_n.main(far))["source_text"]
case("이미지 여러 장: 멀리 떨어진 곳에 같은 문장이 있어도 겹침으로 보지 않고 둘 다 남김",
     st.count(same) == 2 and st.count("제5조") == 8 and st.count("제1조") == 9)

# 실제 사례 (2026-11-29 CJ 계열 앱 가입 동의 화면): 같은 이름의 동의가 필수·선택으로 하나씩 있음
cj_text = ("전체 동의\n필수 서비스 이용에 꼭 필요한 동의\n필수 서비스 이용약관 동의\n필수 개인정보 수집 및 이용 동의\n"
           "선택 선택항목 동의\n선택 개인정보 수집 및 이용 동의\n선택 마케팅 정보 수신 동의\n푸시 알림\n이메일\nSMS\n"
           "선택 CJ옴니서비스 이용을 위한 개인정보 제 3자 제공 동의\n다음")
cj_ui = [{"label": "서비스 이용약관 동의", "required": True, "checked_by_default": None},
         {"label": "개인정보 수집 및 이용 동의", "required": True, "checked_by_default": None},
         {"label": "개인정보 수집 및 이용 동의", "required": False, "checked_by_default": None},
         {"label": "마케팅 정보 수신 동의", "required": False, "checked_by_default": None},
         {"label": "CJ옴니서비스 이용을 위한 개인정보 제 3자 제공 동의", "required": False, "checked_by_default": None}]
ui = json.loads(run(img_n.main([page(cj_text, consent_ui=cj_ui)]))["consent_ui"] or "[]")
case("이미지: 이름이 같아도 필수·선택이 다르면 둘 다 남김", ui == cj_ui)
ui = json.loads(run(img_n.main([page(cj_text, consent_ui=json.dumps(cj_ui, ensure_ascii=False))]))["consent_ui"] or "[]")
case("이미지: LLM이 consent_ui를 JSON 글자로 감싸 보내도 읽음", ui == cj_ui)

two = [page("제1조 개인정보 수집\n① 회사는 이름을 수집합니다."), page("제2조 보유 기간\n① 탈퇴 시 파기합니다.")]
case("이미지 여러 장: 겹침이 없으면 그대로 이어 붙임",
     run(img_n.main(two))["source_text"] == "제1조 개인정보 수집\n① 회사는 이름을 수집합니다.\n제2조 보유 기간\n① 탈퇴 시 파기합니다.")
case("이미지 여러 장: 한 장이 흐려도 나머지로 진행",
     run(img_n.main([page("", readable=False), two[1]]))["source_text"].startswith("제2조"))
case("이미지 여러 장: 약관이 아닌 장이 섞여도 하나라도 약관이면 통과",
     run(img_n.main([page("게임 화면", is_policy=False), two[0]]))["error_code"] == "")
case("이미지 여러 장: 한 장이라도 JSON이 깨지면(출력 끊김) → INTERNAL",
     run(img_n.main([two[0], raw[: len(raw) // 2]]))["error_code"] == "INTERNAL")
c1 = page("(필수) 서비스 이용약관 동의\n(선택) 마케팅 정보 수신 동의",
          consent_ui=[{"label": "서비스 이용약관 동의", "required": True}, {"label": "마케팅 정보 수신 동의", "required": False}])
c2 = page("(선택) 마케팅 정보 수신 동의\n(선택) 위치 기반 서비스 이용 동의",
          consent_ui=[{"label": "마케팅  정보 수신 동의", "required": False}, {"label": "위치 기반 서비스 이용 동의", "required": False}])
ui = json.loads(run(img_n.main([c1, c2]))["consent_ui"])
case("이미지 여러 장: 체크박스를 장 순서대로 모으고 겹친 것은 한 번만",
     [u["label"] for u in ui] == ["서비스 이용약관 동의", "마케팅 정보 수신 동의", "위치 기반 서비스 이용 동의"])

# --- T06 [2] 추출 정리 ---
import copy  # noqa: E402
import random  # noqa: E402

ext_n = load("n2_extract_parse")
try:
    import jsonschema
    EXT_V = jsonschema.Draft202012Validator(json.load(open(os.path.join(ROOT, "prompts", "schema.json"), encoding="utf-8")))
except ImportError:
    EXT_V = None


def ext(llm, app_name="", source_type="text", consent_ui=""):
    o = ext_n.main(llm if isinstance(llm, str) else json.dumps(llm, ensure_ascii=False), app_name, source_type, consent_ui)
    return o, (json.loads(o["extracted"]) if o["extracted"] else None)


def valid(x):
    return EXT_V is None or not list(EXT_V.iter_errors(x))


o, x = ext(filled, source_type="text")
case("추출: OO마켓 정답 예시를 넣으면 그대로 나옴", o["error_code"] == "" and x == filled)
o, x = ext("```json\n" + json.dumps(filled, ensure_ascii=False) + "\n```")
case("추출: ```json 으로 감싸도 읽음", x == filled)
o, x = ext("죄송합니다. 분석할 수 없습니다.")
case("추출: JSON 아님 → EXTRACT_FAILED + 재시도 이유", o["error_code"] == "EXTRACT_FAILED" and o["retry_hint"] and o["extracted"] == "")
cut = json.dumps(filled, ensure_ascii=False)[:3000]
o, x = ext(cut)
case("추출: 출력이 중간에 끊김 → EXTRACT_FAILED, 끊긴 부분을 알려 줌", o["error_code"] == "EXTRACT_FAILED" and cut[-20:] in o["retry_hint"])
o, x = ext({"app_name": "앱"})
case("추출: fields 칸이 없음 → EXTRACT_FAILED", o["error_code"] == "EXTRACT_FAILED")

o, x = ext({"fields": {"third_party": filled["fields"]["third_party"]}})
case("추출: 일부 항목만 와도 나머지를 '찾지 못함'으로 채워 스키마 통과",
     valid(x) and x["fields"]["third_party"] == filled["fields"]["third_party"]
     and x["fields"]["location"] == {"found": False, "evidence": [], "collected": None, "purpose": None, "required": None})
o, x = ext({"fields": {"location": {"found": True, "evidence": [], "collected": True, "purpose": "매장 안내", "required": False}}})
case("추출: found true인데 근거가 없으면 값은 남기고 evidence []로 넘김 (근거 검증이 원문에서 찾거나 찾지 못함으로 내림)",
     x["fields"]["location"]["found"] is True and x["fields"]["location"]["evidence"] == []
     and x["fields"]["location"]["collected"] is True)
o, x = ext({"fields": {"location": {"found": False, "evidence": [], "collected": True, "purpose": "x", "required": True}}})
case("추출: found false면 값도 비움", x["fields"]["location"]["collected"] is None)
bad = {"category": "music", "source_type": "pdf", "app_name": "  ", "fields": {
    "collected_items": {"found": True, "evidence": ["이름을 수집합니다."], "items": [
        {"name": "이름", "data_type": "personal", "required": "yes"}, {"data_type": "contact"}, "전화번호"]},
    "outsourcing": {"found": True, "evidence": [{"text": "배송을 위탁합니다.", "article": "  "}], "contractors": [
        {"name": "가나택배", "task": "배송", "task_type": "shipping"}]},
    "retention": {"found": True, "evidence": [{"text": "5년 보관합니다.", "article": "제7조"}], "items": [
        {"data": "결제 기록", "period_text": "5년", "period_months": "60", "after_withdrawal": True, "legal_basis": ""}]},
    "ads_marketing": {"found": True, "evidence": [{"text": "광고를 보냅니다.", "article": None}],
                      "marketing_messages": {"provided": True, "required": False, "channels": ["kakao", "sms", "sms"]}}}}
o, x = ext(bad)
f = x["fields"]
case("추출: 허용값이 아닌 값은 other/etc/null로, 필수 칸 빠진 원소는 버리고 스키마 통과",
     valid(x) and x["category"] == "etc" and x["source_type"] == "text" and x["app_name"] is None
     and f["collected_items"]["items"] == [{"name": "이름", "data_type": "other", "required": None}]
     and f["collected_items"]["evidence"] == [{"text": "이름을 수집합니다.", "article": None}]
     and f["outsourcing"]["contractors"][0]["task_type"] == "other" and f["outsourcing"]["evidence"][0]["article"] is None
     and f["retention"]["items"][0]["period_months"] == 60 and f["retention"]["items"][0]["legal_basis"] is None
     and f["ads_marketing"]["marketing_messages"]["channels"] == ["other", "sms"]
     and f["ads_marketing"]["personalized_ads"] == {"provided": None, "required": None})
many = {"fields": {"purposes": {"found": True, "items": [], "evidence": [{"text": f"문장 {i}.", "article": None} for i in range(8)]}}}
case("추출: 근거는 항목당 최대 5개까지 남김", len(ext(many)[1]["fields"]["purposes"]["evidence"]) == 5)
o, x = ext(dict(filled, app_name="엘엘엠이 지은 이름", source_type="url"), app_name="사용자가 넣은 이름", source_type="image")
case("추출: app_name·source_type은 입력값 우선", x["app_name"] == "사용자가 넣은 이름" and x["source_type"] == "image")

ui = [{"label": "개인정보 수집 및 이용 동의", "required": True, "checked_by_default": None},
      {"label": "개인정보 수집 및 이용 동의", "required": False, "checked_by_default": False},
      {"label": "마케팅 정보 수신 동의", "required": None, "checked_by_default": None}]
llm_ci = [{"id": "c9", "label": "마케팅 정보 수신 동의", "required": False, "related_fields": ["ads_marketing", "없는키"]},
          {"id": "c1", "label": "개인정보  수집 및 이용 동의", "required": False, "related_fields": ["collected_items"]},
          {"id": "c2", "label": "엘엘엠이 지어낸 동의", "required": False, "related_fields": []}]
o, x = ext({"fields": {}, "consent_items": llm_ci}, source_type="image", consent_ui=json.dumps(ui, ensure_ascii=False))
ci = x["consent_items"]
case("추출: 캡처 체크박스가 있으면 순서·이름·필수 여부는 캡처를 따르고 related_fields만 LLM에서",
     valid(x) and [c["id"] for c in ci] == ["c1", "c2", "c3"] and [c["label"] for c in ci] == [u["label"] for u in ui]
     and ci[0]["related_fields"] == ci[1]["related_fields"] == ["collected_items"]  # 이름이 같으면 관련 항목도 같음
     and ci[2]["related_fields"] == ["ads_marketing"])
case("추출: 캡처에서 필수/선택을 못 읽은 항목은 '필수'로 둠 (꺼도 된다고 잘못 안내하지 않게)", ci[2]["required"] is True)

random.seed(7)


def mutate(v, depth=0):
    if isinstance(v, dict):
        v = {k: mutate(x, depth + 1) for k, x in v.items() if random.random() > 0.08}
        if random.random() < 0.05:
            v["엉뚱한칸"] = "?"
        return v
    if isinstance(v, list):
        return [mutate(x, depth + 1) for x in v if random.random() > 0.1]
    r = random.random()
    if r < 0.06:
        return None
    if r < 0.10:
        return "문자열"
    if r < 0.13:
        return 123
    if r < 0.15:
        return [v]
    return v


def valid_before_verify(x):
    """[2] 추출 정리 출력 검사: 근거를 빠뜨린 항목(found true, evidence [])은 다음 노드가 처리하므로 허용"""
    y = copy.deepcopy(x)
    for f in y["fields"].values():
        if f.get("found") and not f.get("evidence"):
            f["evidence"] = [{"text": "(근거 검증이 채움)", "article": None}]
    return valid(y)


fuzz = [ext(mutate(copy.deepcopy(filled)))[1] for _ in range(300)]
case(f"추출: 무작위로 망가뜨린 출력 {len(fuzz)}개 모두 스키마 통과 (근거 빠진 항목은 근거 검증 몫)",
     EXT_V is not None and all(x is None or valid_before_verify(x) for x in fuzz) and sum(x is not None for x in fuzz) > 200)

# --- T07 [3] 근거 검증 ---
ver_n = load("n3_verify")


def ver(fields_or_doc, source):
    doc = fields_or_doc if "fields" in fields_or_doc else {"schema_version": "1.0", "app_name": None, "category": "etc",
                                                           "source_type": "text", "fields": fields_or_doc,
                                                           "consent_items": []}
    o = ver_n.main(json.dumps(doc, ensure_ascii=False), source)
    return json.loads(o["extracted"]), json.loads(o["verify_report"])


def loc(evs, **kw):
    base = {"found": True, "evidence": evs, "collected": True, "purpose": "매장 안내", "required": False}
    base.update(kw)
    return {"location": base}


SRC = "제9조 (위치정보의 처리)\n① 회사는 이용자가 선택 동의한 경우 주변 매장 안내를 위하여 위치정보를 수집합니다.\n② 위치정보는 1년간 보관합니다."
E = "회사는 이용자가 선택 동의한 경우 주변 매장 안내를 위하여 위치정보를 수집합니다."
# 이슈 완료 조건 4가지
x, rep = ver(loc([{"text": E, "article": "제9조 ①"}]), SRC)
case("근거 검증: ① 원문 그대로 → 인정, verified true, 조항 유지",
     x["fields"]["location"]["evidence"] == [{"text": E, "article": "제9조 ①", "verified": True}] and rep["exact"] == 1)
x, rep = ver(loc([{"text": "회사는  이용자가 선택동의한 경우\n주변 매장 안내를 위하여 위치정보를 수집합니다.", "article": None}]), SRC)
case("근거 검증: ② 공백·줄바꿈만 다름 → 인정", x["fields"]["location"]["found"] and rep["exact"] == 1)
x, rep = ver(loc([{"text": "회사는 이용자가 선택 동의한 경우 근처 가게 소개를 위하여 위치를 모읍니다.", "article": None}]), SRC)
case("근거 검증: ③ 일부 단어가 바뀜 → 인정하지 않고 찾지 못함으로 내림",
     x["fields"]["location"] == ver_n._default_field("location") and rep["dropped"] == 1 and rep["downgraded"] == ["location"])
x, rep = ver(loc([{"text": "회사는 이용자의 위치정보를 광고 업체에 판매합니다.", "article": "제9조 ①"}]), SRC)
case("근거 검증: ④ 원문에 없는 문장 → found false, 값도 비움",
     x["fields"]["location"]["found"] is False and x["fields"]["location"]["collected"] is None and rep["dropped"] == 1)

# 실제로 만난 경우들
TECH = ("기술 정보. 이용자가 서비스를 이용할 때 당사는 특정 기기, 브라우저 및 네트워크 정보를 자동으로 수집합니다. "
        "이러한 정보에는 이용자의 IP 주소, 고유 기기 식별자, 광고 식별자, 네트워크 유형 및 연결, 기기 모델, 기기 제조업체, "
        "운영 체제, 기기 해상도, 시스템 언어 및 지역, 그리고 배터리 정보가 포함됩니다.")
typo = ("이러한 정보에는 이용자의 IP 주소, 고유 기기 식별자, 광고 식별자, 네트워크 유형 및 연결, 기기 모델, 기기 제조업체, "
        "운영 체제, 기기 해수도, 시스템 언어 및 지역, 그리고 배터리 정보가 포함됩니다.")
x, rep = ver({"collected_items": {"found": True, "items": [], "evidence": [{"text": typo, "article": None}]}}, TECH)
ev0 = x["fields"]["collected_items"]["evidence"][0]["text"]
case("근거 검증: 한 글자 틀린 근거(해상도→해수도, CapCut)는 인정하고 원문 문장으로 바꿈",
     "기기 해상도" in ev0 and "해수도" not in ev0 and rep["fuzzy"] == 1 and rep["replaced"][0]["ratio"] >= 0.9)
NEG_SRC = "제5조 (개인정보의 제3자 제공)\n① 회사는 이용자의 개인정보를 원칙적으로 외부 업체에 제공하지 않습니다. 다만 법령에 따른 경우는 예외로 합니다."
x, rep = ver({"third_party": {"found": True, "provides": True, "has_legal_exception": True, "recipients": [],
                              "evidence": [{"text": "회사는 이용자의 개인정보를 원칙적으로 외부 업체에 제공합니다.", "article": "제5조 ①"}]}},
             NEG_SRC)
case("근거 검증: 부정어만 다른 근거(제공하지 않습니다↔제공합니다)는 비슷해도 인정하지 않음",
     x["fields"]["third_party"]["found"] is False and rep["dropped"] == 1)
TABLE_SRC = ("| 보관 정보\n| 보관 기간\n| 보관 사유(법령 및 조문)\n| 계약 또는 청약철회 등에 관한 기록\n| 5년\n"
             "| 전자상거래 등에서의 소비자보호에 관한 법률 제6조 및 같은 법 시행령 제6조 제1항 제2호\n제4조 [개인정보의 보유 및 이용 기간]")
x, rep = ver({"retention": {"found": True, "items": [], "evidence": [
    {"text": "계약 또는 청약철회 등에 관한 기록 | 5년 | 전자상거래 등에서의 소비자보호에 관한 법률 제6조 및 같은 법 시행령 제6조 제1항 제2호",
     "article": "제4조"}]}}, TABLE_SRC)
case("근거 검증: 표 칸을 | 로 이어 붙인 근거(프로그래머스)도 인정", x["fields"]["retention"]["found"] and rep["exact"] == 1)
PG_SRC = ("| 제공받는 자\n| 제공 목적\n| 제공 정보\n| 보유 및\n이용기간\n|\n시험 주관 및 참여 기관\n| 응시자 감독\n"
          "| 컴퓨터 화면 기록, 웹캠 또는 휴대전화 카메라로 촬영된 영상\n| 시험 종료 후 30일까지\n|\n"
          "| 접속로그, 인터넷 등 이용기록\n| 3개월\n| 통신비밀보호법 제15조의2")
x, rep = ver({"third_party": {"found": True, "provides": True, "has_legal_exception": False, "recipients": [], "evidence": [
    {"text": "시험 주관 및 참여 기관: 응시자 감독, 컴퓨터 화면 기록, 웹캠 또는 휴대전화 카메라로 촬영된 영상, 시험 종료 후 30일까지",
     "article": None}]},
    "retention": {"found": True, "items": [], "evidence": [{"text": "| 접속로그, 인터넷 등 이용기록 | 3개월", "article": None}]}}, PG_SRC)
t3 = x["fields"]["third_party"]["evidence"][0]["text"]
r3 = x["fields"]["retention"]["evidence"][0]["text"]
case("근거 검증: 표 칸을 : , 로 바꾼 근거(프로그래머스 실제)는 원문으로 바꾸고, 앞뒤 | 는 뗌",
     rep["fuzzy"] == 1 and t3 == "시험 주관 및 참여 기관 | 응시자 감독 | 컴퓨터 화면 기록, 웹캠 또는 휴대전화 카메라로 촬영된 영상 | 시험 종료 후 30일까지"
     and r3 == "접속로그, 인터넷 등 이용기록 | 3개월")
TWO = "당사는 다음과 같은 목적으로 이용자의 정보를 사용합니다.\n• 이용자가 이용자 콘텐츠를 생성, 수정, 공유할 수 있도록 하는 등 서비스를 운영,"
x, rep = ver({"purposes": {"found": True, "items": [], "evidence": [
    {"text": "당사는 다음과 같은 목적으로 이용자의 정보를 사용합니다. • 이용자가 이용자 콘텐츠를 생성, 수정, 공유할 수 있도록 하는 등 서비스를 운영",
     "article": "2."}]}}, TWO)
case("근거 검증: 두 줄에 걸친 근거·글머리 기호(CapCut)도 인정", x["fields"]["purposes"]["found"] and rep["dropped"] == 0)
x, rep = ver(loc([{"text": "Account Information. Such information may include your “date of birth” and your user proﬁle.", "article": None}]),
             "1. Information We Collect\nAccount Information. Such information may include your \"date of birth\" and your user profile.")
case("근거 검증: 따옴표 모양·합자(ﬁ)·대소문자 차이는 같은 글자로 봄", x["fields"]["location"]["found"] and rep["exact"] == 1)
x, rep = ver(loc([{"text": E, "article": "제19조 ③"}, {"text": E, "article": "제9조 ①"}]), SRC)
evs = x["fields"]["location"]["evidence"]
case("근거 검증: 원문에 없는 조항 번호는 null, 같은 근거가 두 번이면 한 번만",
     len(evs) == 1 and evs[0]["article"] is None and rep["article_removed"] == 1)
x, rep = ver(loc([{"text": "없는 문장입니다 정말로 없는 문장.", "article": None}, {"text": E, "article": "제9조 ①"}]), SRC)
case("근거 검증: 일부 근거만 검증되면 그것만 남기고 found 유지",
     x["fields"]["location"]["found"] and len(x["fields"]["location"]["evidence"]) == 1 and rep["dropped"] == 1)

# 중간 생략 인용 (무신사 2026-11-30 실제 사례)
WD_SRC = ("7.2 권리 행사방법\n정보주체는 언제든지 서비스에서 직접 자신의 개인정보를 열람하거나 정정, 삭제할 수 있으며, "
          "\"회원탈퇴\"를 통해 개인정보의 처리에 대한 동의를 철회할 수 있습니다.\n1. 무신사: 마이 > 설정 > 회원탈퇴")
WD_FULL = WD_SRC.split("\n")[1]
x, rep = ver({"withdrawal": {"found": True, "methods": [{"channel": "in_app", "detail": "회원탈퇴"}], "evidence": [
    {"text": "정보주체는 \"회원탈퇴\"를 통해 개인정보의 처리에 대한 동의를 철회할 수 있습니다.", "article": "7.2"}]}}, WD_SRC)
case("근거 검증: 문장 중간만 생략한 인용은 인정하고 원문 전체 문장으로 바꿈 (소제목은 붙이지 않음)",
     rep["abridged"] == 1 and x["fields"]["withdrawal"]["evidence"][0]["text"] == WD_FULL)
NEG_ABR = "회사는 이용자의 개인정보를 광고 업체에 제공하지 않으며, 배송 업체에는 주소를 제공합니다."
x, rep = ver({"third_party": {"found": True, "provides": True, "has_legal_exception": False, "recipients": [], "evidence": [
    {"text": "회사는 이용자의 개인정보를 광고 업체에 제공합니다.", "article": None}]}}, NEG_ABR)
case("근거 검증: 생략한 부분에 부정어(않)가 있으면 인정하지 않음 (\"제공하지 않으며\"를 빼서 뜻이 뒤집힌 인용)",
     rep["abridged"] == 0 and x["fields"]["third_party"]["found"] is False)

# 근거를 빠뜨린 항목: 원문에서 근거를 찾아 채움 (무신사 2026-11-30: 제3자 제공 근거만 빠뜨림)
TP_SRC = ("2. 개인정보의 제3자 제공\n회사는 다음의 하나에 해당되는 경우 개인정보를 제3자에게 제공합니다.\n"
          "2.1 정보주체의 동의를 받아 개인정보를 제3자 제공하는 경우\n(주)무신사페이먼츠\n무신사머니 서비스 제공")
x, rep = ver({"third_party": {"found": True, "provides": True, "has_legal_exception": False, "evidence": [],
                              "recipients": [{"name": "(주)무신사페이먼츠", "purpose": "무신사머니", "purpose_type": "service",
                                              "data_items": [], "data_types": [], "required": True}]}}, TP_SRC)
ev_tp = x["fields"]["third_party"]["evidence"]
case("근거 검증: 근거를 빠뜨린 항목은 원문에서 근거 문장을 찾아 채움 (완전한 문장 우선, 소제목·짧은 줄 제외)",
     rep["auto_evidence"] == ["third_party"] and ev_tp and ev_tp[0]["text"] == "회사는 다음의 하나에 해당되는 경우 개인정보를 제3자에게 제공합니다."
     and all(e["verified"] for e in ev_tp))
x, rep = ver({"third_party": {"found": True, "provides": True, "has_legal_exception": False, "evidence": [],
                              "recipients": [{"name": "가나다광고", "purpose": "광고", "purpose_type": "ads",
                                              "data_items": [], "data_types": [], "required": False}]}}, SRC)
case("근거 검증: 근거를 빠뜨렸고 원문에서도 못 찾으면 찾지 못함으로 내림",
     x["fields"]["third_party"]["found"] is False and rep["downgraded"] == ["third_party"] and not rep["auto_evidence"])
x, rep = ver({"third_party": {"found": True, "provides": True, "has_legal_exception": False,
                              "evidence": [{"text": "광고 업체에 판매합니다.", "article": None}],
                              "recipients": [{"name": "(주)무신사페이먼츠", "purpose": "x", "purpose_type": "ads",
                                              "data_items": [], "data_types": [], "required": False}]}}, TP_SRC)
case("근거 검증: 근거를 냈는데 모두 원문에 없으면(지어냄) 자동으로 찾지 않고 찾지 못함으로 내림",
     x["fields"]["third_party"]["found"] is False and not rep["auto_evidence"])

# 항목마다 근거 (콴다 2026-11-30: 근거가 일반 원칙 문장뿐, '탈퇴 후 보관' 표 줄이 없었음)
QANDA_RET = ("가. 개인정보의 보유 및 이용기간\n콴다팀은 원칙적으로 동의를 받은 기간의 범위에서 개인정보를 보관하고, 목적이 달성되면 지체 없이 파기합니다.\n"
             "| 보존항목\n| 근거법령\n| 보존기간\n| 계약 또는 청약철회 등에 관한 기록\n| 전자상거래 등에서의 소비자보호에 관한 법률\n| 5년\n"
             "| 서비스 방문기록, 접속로그, 접속 IP\n| 통신비밀보호법\n| 3개월")
x, rep = ver({"retention": {"found": True, "evidence": [
    {"text": "콴다팀은 원칙적으로 동의를 받은 기간의 범위에서 개인정보를 보관하고, 목적이 달성되면 지체 없이 파기합니다.", "article": None}],
    "items": [{"data": "계약 또는 청약철회 등에 관한 기록", "period_text": "5년", "period_months": 60, "after_withdrawal": True,
               "legal_basis": "전자상거래법"},
              {"data": "서비스 방문기록, 접속로그, 접속 IP", "period_text": "3개월", "period_months": 3, "after_withdrawal": False,
               "legal_basis": "통신비밀보호법"}]}}, QANDA_RET)
ev_r = [e["text"] for e in x["fields"]["retention"]["evidence"]]
case("근거 검증: 탈퇴 후 보관 항목의 근거가 없으면 그 이름이 든 원문 표 줄(이름·법령·기간)을 근거에 더함",
     len(ev_r) == 2 and ev_r[1].startswith("계약 또는 청약철회 등에 관한 기록") and "5년" in ev_r[1]
     and rep["item_evidence"] == [{"field": "retention", "added": 1}])
x, rep = ver(copy.deepcopy(filled), policy)
case("근거 검증: OO마켓처럼 항목마다 근거가 이미 있으면 더하지 않음", rep["item_evidence"] == [])
case("근거 검증: OO마켓은 자동 수집 위치가 없어 위치 보정 안 함", rep["auto_location"] is None)

# 자동 수집 위치 = 필수 (틱톡·인스타그램 2026-11-30: LLM이 IP·SIM 기반 위치를 계속 선택으로 냄)
TT = "당사는 SIM 카드 및/또는 IP 주소에 기반한 위치 정보를 포함하여 귀하의 대략적인 위치에 대한 정보를 수집합니다."
TT_SRC = "자동으로 수집되는 정보\n" + TT + "\n정확한 위치 정보는 귀하의 동의를 받아 수집합니다."
GPS = "정확한 위치 정보는 귀하의 동의를 받아 수집합니다."
x, rep = ver({"location": {"found": True, "evidence": [{"text": GPS, "article": None}], "collected": True,
                           "purpose": "맞춤 콘텐츠", "required": False},
              "collected_items": {"found": True, "evidence": [{"text": GPS, "article": None}],
                                  "items": [{"name": "정확한 위치", "data_type": "location", "required": False}]}}, TT_SRC)
lo, ci = x["fields"]["location"], x["fields"]["collected_items"]
case("근거 검증: IP·SIM 기반 대략적 위치가 원문에 있으면 위치정보를 필수로, 그 문장을 첫 근거로",
     lo["required"] is True and lo["evidence"][0]["text"] == TT and lo["evidence"][0]["verified"] and len(lo["evidence"]) == 2
     and rep["auto_location"])
case("근거 검증: 자동 수집 위치는 수집 항목에 필수로 따로 더하고, 선택 GPS 항목은 그대로 둠",
     ci["items"][0]["required"] is False and ci["items"][1] == {"name": ver_n.AUTO_LOCATION_ITEM, "data_type": "location", "required": True}
     and any(e["text"] == TT for e in ci["evidence"]))
x, rep = ver(copy.deepcopy(filled), policy + "\n" + TT)
case("근거 검증: OO마켓 원문에 자동 수집 위치 문장을 더하면 보정되고, 보정 후에도 스키마 통과",
     rep["auto_location"] and x["fields"]["location"]["required"] is True and valid(x))
x, rep = ver({}, "또한 저희는 위치 서비스 기능이 해제된 경우에도 일부 위치 관련 정보를 수신하고 이용합니다.")
case("근거 검증: LLM이 위치를 못 찾았어도 '위치 서비스를 꺼도 수집' 문장이 있으면 위치정보 찾음·필수",
     x["fields"]["location"]["found"] is True and x["fields"]["location"]["required"] is True)
KK = ("서비스 이용 내역에는 단말기정보(단말기 종류 및 기기 식별값, OS 정보), IP주소, 쿠키, 방문 및 접속기록, "
      "이용자가 입력한 검색어, 위치정보 등이 포함될 수 있습니다.")
x, rep = ver({}, "당사는 기술적 정보를 기반으로 한 귀하의 대략적인 위치 데이터(예: IP 주소)를 수집합니다.")
case("근거 검증: '대략적인 위치 데이터(예: IP 주소)를 수집합니다'는 자동 수집 위치 (테무)", x["fields"]["location"]["required"] is True)
x, rep = ver({}, KK)
case("근거 검증: 자동 수집 목록(서비스 이용 내역)에 위치정보가 있으면 필수 (카카오톡)", x["fields"]["location"]["required"] is True)
for src, why in [("서비스 이용 시\nIP주소, 쿠키, 서비스 이용 기록, 기기정보, 위치정보, 이미지 및 음성 정보", "쉼표로 나열된 표 칸"),
                 ("파트너로부터 수집하는 정보로서는 식별자, IP주소, 기기정보 일부 및 위치정보를 포함하는 고객에 관한 행동 내역 등이 있습니다.",
                  "파트너에게 받는 정보"),
                 ("서비스 이용 과정에서 IP 주소, 쿠키, 방문 일시가 자동으로 생성되어 수집될 수 있습니다.", "위치 언급 없는 IP"),
                 ("위치 데이터. 사용자 디바이스 위치에 대한 데이터로, 정확한 위치 정보(일반적으로 GPS, 셀 타워, Wi-Fi 핫스팟 위치를 기반으로 함) "
                  "또는 정확하지 않은 대략적인 위치 정보(예: IP 주소나 계정 프로필에 등록된 도시 또는 우편 번호를 통해 추론된 정보)일 수 있습니다.",
                  "위치 데이터의 종류만 설명하는 문장 (마인크래프트)")]:
    x, rep = ver({}, src)
    case(f"근거 검증: {why}는 자동 수집 위치로 보지 않음", rep["auto_location"] is None and "location" not in x["fields"])

x, rep = ver(copy.deepcopy(filled), policy)
case(f"근거 검증: OO마켓 정답 예시는 근거 {len(evidence)}개 모두 그대로 인정, 내려가는 항목 없음",
     rep["exact"] == len(evidence) and rep["dropped"] == 0 and not rep["downgraded"]
     and all(e.get("verified") for f in x["fields"].values() for e in f["evidence"]))
fz = [ver(d, policy)[0] for d in fuzz if d is not None]
case(f"근거 검증: 추출 정리를 거친 무작위 출력 {len(fz)}개도 검증 후 모두 스키마 통과", all(valid(d) for d in fz))

# --- T08 [3] 신호등 판정 (규칙 자체 테스트는 data/scripts/test_judge.py + prompts/rules_cases.json) ---
judge_n = load("n3_judge")


def jmain(doc):
    o = judge_n.main(doc if isinstance(doc, str) else json.dumps(doc, ensure_ascii=False))
    return (json.loads(o["judged"]) if o["judged"] else None), o["error_code"]


j, code = jmain(ver(copy.deepcopy(filled), policy)[0])
case("신호등 판정: OO마켓(근거 검증 후) → 정상, 종합 주의, 카드 6개",
     code == "" and j["overall"] == "caution" and j["shown_count"] == 6)
case("신호등 판정: 모든 카드·항목 결과에 규칙 ID가 붙음",
     all(c["rule_id"] in judge_n.RULES for c in j["cards"])
     and all(v["rule_id"] in judge_n.RULES for v in j["field_results"].values()) and j["overall_rule_id"].startswith("R-OV-"))
consent_only = {"schema_version": "1.0", "app_name": None, "category": "etc", "source_type": "image",
                "fields": {k: ver_n._default_field(k) for k in ver_n.FIELDS},
                "consent_items": [{"id": "c1", "label": "마케팅 정보 수신 동의", "required": False,
                                   "checked_by_default": None, "related_fields": ["ads_marketing"]}]}
j, code = jmain(consent_only)
case("신호등 판정: 동의 화면만(10개 항목 모두 못 찾음) → INSUFFICIENT_POLICY", j is None and code == "INSUFFICIENT_POLICY")
j, code = jmain("{망가진 JSON")
case("신호등 판정: 읽을 수 없는 입력 → JUDGE_FAILED, 에러 응답에서 INTERNAL",
     code == "JUDGE_FAILED" and json.loads(err_n.main(code)["result"])["error"]["code"] == "INTERNAL")
pg = copy.deepcopy(filled)
pg["fields"]["overseas_transfer"] = {"found": True, "transfers": [], "evidence": [
    {"text": "해외 서비스를 이용하는 경우 별도로 동의를 받아 국외로 개인정보를 위탁하고 있습니다.", "article": "제6조 ①", "verified": True}]}
j, _ = jmain(pg)
case("신호등 판정: 국외 이전 대상 없이 '옮길 수 있다'만 있으면 주의 R-OT-03 (프로그래머스)",
     j["field_results"]["overseas_transfer"] == {"level": "caution", "rule_id": "R-OT-03"})

def first_evidence(field, value, texts):
    """value를 field에 넣고 판정한 카드의 (rule_id, 근거 문장 목록)"""
    doc = copy.deepcopy(filled)
    doc["fields"][field] = dict(value, found=True,
                                evidence=[{"text": t, "article": None, "verified": True} for t in texts])
    card = next(c for c in jmain(doc)[0]["cards"] if c["field"] == field)
    return card["rule_id"], [e["text"] for e in card["evidence"]]


def kept(data, period_text, months, basis, after=True):
    return {"data": data, "period_text": period_text, "period_months": months, "after_withdrawal": after,
            "legal_basis": basis}


# 실제 사례 (2026-11-30 가상 약관): 접속 기록 3개월 '주의' 카드의 근거로 "탈퇴 시 지체 없이 파기"가 보였음
GONE = "회사는 회원 탈퇴 시 개인정보를 지체 없이 파기합니다."
LOG = "다만 접속 기록은 「통신비밀보호법」에 따라 회원 탈퇴 후에도 3개월간 보관한 뒤 파기합니다."
ret = {"items": [kept("개인정보", "지체 없이", None, None, after=False), kept("접속 기록", "3개월", 3, "통신비밀보호법")]}
case("근거 순서: 보유 기간 주의(R-RE-01)는 탈퇴 후 보관 문장(제4조 ②)이 첫 번째",
     first_evidence("retention", ret, [GONE, LOG]) == ("R-RE-01", [LOG, GONE]))
case("근거 순서: 이미 맞는 순서면 그대로", first_evidence("retention", ret, [LOG, GONE])[1] == [LOG, GONE])
case("근거 순서: 겹치는 내용이 없으면 원래 순서", first_evidence("retention", ret, ["가나다라.", GONE])[1] == ["가나다라.", GONE])
# data/results/megastudy: 법정 보관(5년)이 아니라 규칙에 걸린 대상(아이디 영구보관)의 문장이 먼저
LAW5 = "계약 또는 청약철회 등에 관한 기록 : 5년 (전자상거래 등에서의 소비자보호에 관한 법률 제6조)"
FOREVER = "회원 가입 및 관리 : 회원 탈퇴 시까지 (중복가입 방지를 위해 아이디는 영구보관)"
case("근거 순서: R-RE-02는 근거 없이·상한을 넘겨 보관하는 대상의 문장이 먼저",
     first_evidence("retention", {"items": [kept("계약 또는 청약철회 기록", "5년", 60, "전자상거래법"),
                                            kept("회원 아이디", "영구보관", None, None)]},
                    [LAW5, FOREVER]) == ("R-RE-02", [FOREVER, LAW5]))
# data/results/band: "5 년"처럼 띄어 쓰고, "전자상거래법"이 긴 법령명으로 적힘
BAND = "전자상거래 등에서의 소비자보호에 관한 법률 제 6 조 계약 또는 청약철회 등에 관한 기록 5 년"
case("근거 순서: 띄어 쓴 기간(5 년)과 긴 법령명도 같은 것으로 봄",
     first_evidence("retention", {"items": [kept("계약 또는 청약철회 등에 관한 기록", "5년", 60, "전자상거래법")]},
                    [GONE, BAND])[1] == [BAND, GONE])
case("근거 순서: 기간 1년은 11년에 걸리지 않음",
     first_evidence("retention", {"items": [kept("가입 정보", "1년", 12, None)]},
                    ["11년 동안 운영했어요.", "탈퇴 후 1년간 보관합니다."])[1][0] == "탈퇴 후 1년간 보관합니다.")
# data/results/elice, naver, youtube, pokemongo
BASIC, RRN = "처리 항목: 이름, 로그인 ID, 이메일", "처리 항목: 휴대전화번호, 주민등록번호(디지털융합훈련 과정)"
case("근거 순서: 민감정보 위험(R-CI-01)은 그 정보가 적힌 문장이 먼저",
     first_evidence("collected_items", {"items": [{"name": "주민등록번호", "data_type": "sensitive", "required": True}]},
                    [BASIC, RRN]) == ("R-CI-01", [RRN, BASIC]))
MEMBER = "이용자 식별 등 회원관리를 위하여 개인정보를 이용합니다."
ADS = "콘텐츠와 광고를 포함한 맞춤 서비스 제공을 위하여 개인정보를 이용합니다."
case("근거 순서: 필수 광고 목적(R-PU-01)은 광고 문장이 먼저",
     first_evidence("purposes", {"items": [{"purpose": "맞춤 서비스 및 광고 제공", "purpose_type": "ads", "required": True}]},
                    [MEMBER, ADS]) == ("R-PU-01", [ADS, MEMBER]))
NOSHARE = "Google은 다음 경우를 제외하고 사용자 개인정보를 공유하지 않습니다."
PARTNER = "개인 식별이 불가능한 정보를 파트너(예: 게시자, 광고주)와 공유할 수 있습니다."
case("근거 순서: 광고 목적 제공(R-TP-01)은 광고 상대와 공유하는 문장이 먼저",
     first_evidence("third_party", {"provides": True, "has_legal_exception": True, "recipients": [
         {"name": "제휴 파트너(광고주, 게시자 등)", "purpose": "광고 및 측정", "purpose_type": "ads"}]},
                    [NOSHARE, PARTNER]) == ("R-TP-01", [PARTNER, NOSHARE]))
KID, PARENT = "Residents of the Republic of Korea, anyone under 14 years old.", "Verifiable parental consent is required."
case("근거 순서: 보호자 동의(R-CH-90)는 동의를 받는다는 문장이 먼저",
     first_evidence("children_under_14", {"accepts_children": True, "guardian_consent": True, "method": None},
                    [KID, PARENT]) == ("R-CH-90", [PARENT, KID]))

outs = [jmain(ver(d, policy)[0]) for d in fuzz if d is not None]
case(f"신호등 판정: 추출 정리·근거 검증을 거친 무작위 출력 {len(outs)}개도 멈추지 않고 판정 (JUDGE_FAILED 없음)",
     all(c in ("", "INSUFFICIENT_POLICY") for _, c in outs)
     and all(all(c["rule_id"] in judge_n.RULES for c in j["cards"]) for j, _ in outs if j))

# --- T09 [4] 요약 준비 · [4] 결과 조립 ---
prep_n, asm_n = load("n4_summary_input"), load("n4_assemble")
try:
    import jsonschema
    _rs = json.load(open(os.path.join(ROOT, "docs", "result.schema.json"), encoding="utf-8"))
    RES_OK = jsonschema.Draft202012Validator({"$defs": _rs["$defs"], "$ref": "#/$defs/ok"})
    res_ok = lambda r: not list(RES_OK.iter_errors(r))  # noqa: E731
except ImportError:
    res_ok = lambda r: True  # noqa: E731

ex_v = ver(copy.deepcopy(filled), policy)[0]
jd = json.loads(judge_n.main(json.dumps(ex_v, ensure_ascii=False))["judged"])
li = json.loads(prep_n.main(json.dumps(jd, ensure_ascii=False), json.dumps(ex_v, ensure_ascii=False))["llm_input"])
case("요약 준비: 원문 전체는 넣지 않음 (근거는 카드마다 앞부분만)",
     policy[:200] not in json.dumps(li, ensure_ascii=False)
     and all(len(e) <= prep_n.EVIDENCE_CHARS for c in li["cards"] for e in c["evidence"]))
case("요약 준비: 확인 불가 카드는 제목을 만들지 않게 따로, 마지막 줄 규칙 문구 전달",
     li["unknown_fields"] == ["만 14세 미만 아동"] and li["summary_lines_needed"] == 2
     and li["summary_last_line"] == "선택 항목 4개는 꺼도 가입할 수 있어요")
trig = {c["field"]: c["trigger"] for c in li["cards"]}
case("요약 준비: 카드마다 판정에 걸린 항목(trigger)을 넘김 (OO마켓: 광고 업체 3곳, 미국 카타클라우드)",
     "마바애드" in (trig.get("third_party") or "") and "카타클라우드" in (trig.get("overseas_transfer") or "")
     and "결제 및 재화 공급 기록" in (trig.get("retention") or ""))
COUPANG_RET = {"found": True, "items": [
    {"data": "회원 가입 정보", "period_text": "회원탈퇴 시 90일", "period_months": 3, "after_withdrawal": True, "legal_basis": None},
    {"data": "대금결제 및 재화 공급 기록", "period_text": "5년", "period_months": 60, "after_withdrawal": True,
     "legal_basis": "전자상거래법"}]}
t = prep_n.trigger_of(judge_n.judge_field("retention", {**COUPANG_RET, "evidence": [{"text": "x"}]})[0], COUPANG_RET)
case("요약 준비: 쿠팡 보유 기간 trigger는 '회원 가입 정보 90일, 법 근거 없음'만 (법정 보관인 결제 기록 5년은 빠짐)",
     t is not None and "회원 가입 정보" in t and "90일" in t and "대금결제" not in t)
case("요약 준비: 법정 보존 기간 표가 판정 노드(n3_judge)와 같음", prep_n.LEGAL_MAX_MONTHS == judge_n.LEGAL_MAX_MONTHS)
case("요약 준비: 주민등록번호 기준(RRN)이 판정 노드(n3_judge)와 같음", prep_n.RRN.pattern == judge_n.RRN.pattern)
_ci = [{"name": "주민등록번호", "data_type": "sensitive", "required": True},
       {"name": "건강 정보", "data_type": "sensitive", "required": True},
       {"name": "위치", "data_type": "location", "required": True}]
case("요약 준비: 수집 항목 규칙별로 걸린 항목이 판정 노드와 같음 (R-CI-01·02·03·91)",
     all([i["name"] for i in prep_n._ci_hits(r, _ci)] == [i["name"] for i in judge_n._ci_hits(r, {"items": _ci})]
         for r in ("R-CI-01", "R-CI-02", "R-CI-03", "R-CI-91")))

mock_ok = json.load(open(os.path.join(ROOT, "docs", "mock", "result_ok.json"), encoding="utf-8"))
good = {"summary": mock_ok["summary"][:2],
        "card_titles": {c["field"]: c["title"] for c in mock_ok["cards"] if c["level"] != "unknown"},
        "optional": {o["id"]: {"title": o["title"], "desc": o["desc"]} for o in mock_ok["optional_items"]},
        "withdraw_guide": mock_ok["withdraw_guide"]}


def amain(llm_text, ex=ex_v, j=jd):
    o = asm_n.main(json.dumps(j, ensure_ascii=False), json.dumps(ex, ensure_ascii=False), llm_text)
    return json.loads(o["result"]), json.loads(o["assemble_report"])


r, rep = amain("```json\n" + json.dumps(good, ensure_ascii=False) + "\n```")
case("결과 조립: 좋은 LLM 출력(코드 블록 감싸도 됨) → 그대로 쓰고 기본 문장 0개, result.schema.json 통과",
     rep["fallback"] == [] and res_ok(r) and r["summary"] == mock_ok["summary"]
     and [c["title"] for c in r["cards"]] == [c["title"] for c in mock_ok["cards"]])
case("결과 조립: 분석 날짜(한국 시간)와 '법률 자문이 아님' 문구가 항상 있음",
     re.match(r"^\d{4}-\d{2}-\d{2}$", r["analyzed_at"]) and "법률 자문이 아니에요" in r["disclaimer"])
r, rep = amain("")
case("결과 조립: LLM이 실패해 빈 문자열이어도 기본 문장으로 계약 형식 결과",
     res_ok(r) and not rep["llm_parsed"] and len(r["summary"]) == 3 and all(c["title"] for c in r["cards"])
     and r["summary"][2] == "선택 항목 4개는 꺼도 가입할 수 있어요")
bad = copy.deepcopy(good)
bad["card_titles"]["third_party"] = "제3자에게 개인정보를 제공해요"
bad["card_titles"]["retention"] = "탈퇴해도 결제 기록은 10년 보관돼요"
bad["card_titles"]["outsourcing"] = "배송 업무를 외부 업체에 맡기는데 그 업체가 어디인지 자세히 적혀 있어요"
bad["summary"][0] = {"level": "normal"}
bad["level"] = "normal"
bad["cards"] = [{"field": "third_party", "level": "normal"}]
r, rep = amain(json.dumps(bad, ensure_ascii=False))
why = {f["where"]: f["why"] for f in rep["fallback"]}
case("결과 조립: 법률 용어·없는 숫자(10년)·글자 수 초과·문자열 아님 → 그 문장만 기본 문장으로",
     why.get("cards.third_party", "").startswith("법률 용어") and "10" in why.get("cards.retention", "")
     and "자 >" in why.get("cards.outsourcing", "") and why.get("summary.1") == "비었음"
     and r["cards"][0]["title"] == asm_n.FALLBACK_TITLE["R-TP-01"] and len(rep["fallback"]) == 4)
case("결과 조립: LLM이 등급·카드를 바꾸려 해도 판정 결과 그대로 (level·reason·note·근거)",
     [(c["level"], c["rule_id"], c["reason"], c["note"], c["evidence"]) for c in r["cards"]]
     == [(c["level"], c["rule_id"], c["reason"], c["note"], c["evidence"]) for c in jd["cards"]] and r["overall"] == "caution")
nowd = copy.deepcopy(ex_v)
nowd["fields"]["withdrawal"] = ver_n._default_field("withdrawal")
r, _ = amain(json.dumps(good, ensure_ascii=False), ex=nowd, j=json.loads(judge_n.main(json.dumps(nowd, ensure_ascii=False))["judged"]))
case("결과 조립: 약관에서 동의 취소 방법을 못 찾았으면 LLM이 써도 withdraw_guide null", r["withdraw_guide"] is None)
pgw = copy.deepcopy(ex_v)
pgw["fields"]["withdrawal"] = {"found": True, "methods": [{"channel": "in_app", "detail": "마이페이지 > 계정 관리"},
                                                        {"channel": "in_app", "detail": "회원탈퇴"}],
                               "evidence": [{"text": "이용자는 언제든지 [회원탈퇴]를 통해 개인정보의 수집 및 이용 동의 철회가 가능합니다.",
                                             "article": "제8조 ④", "verified": True}]}
pgj = json.loads(judge_n.main(json.dumps(pgw, ensure_ascii=False))["judged"])
r, rep = amain('{"withdraw_guide": "앱 내 마이페이지 > 계정 관리 > 회원탈퇴 메뉴에서 언제든 취소해요."}', ex=pgw, j=pgj)
r2, rep2 = amain('{"withdraw_guide": "마이페이지 > 계정 관리에서 정보를 보고, 회원탈퇴로 동의를 끌 수 있어요."}', ex=pgw, j=pgj)
case("결과 조립: 원문 메뉴 두 개를 합쳐 없는 경로를 만들면(프로그래머스 실제) 기본 문장, 따로 쓰면 통과",
     any("메뉴 경로" in f["why"] for f in rep["fallback"]) and "회원탈퇴" in r["withdraw_guide"]
     and not [f for f in rep2["fallback"] if f["where"] == "withdraw_guide"])
case("결과 조립: 메뉴 경로 칸 이름 뒤의 쉼표·마침표는 빼고 비교 (콴다 '설정 > 회원탈퇴, 이메일')",
     asm_n.menu_steps("전체메뉴 > 설정 > 회원탈퇴, 이메일") == ["전체메뉴>설정", "설정>회원탈퇴"]
     and asm_n.problem("설정 > 회원탈퇴, 이메일로 요청해요.", "withdraw_guide", set(), "전체메뉴>설정>회원탈퇴") is None)
r, _ = amain('{"card_titles": {"children_under_14": "만 14세 미만도 가입할 수 있어요"}}')
case("결과 조립: 확인 불가 카드 제목은 LLM이 써도 고정 문구",
     [c["title"] for c in r["cards"] if c["level"] == "unknown"] == ["만 14세 미만 가입 방법은 약관에서 찾을 수 없어요"])
case("결과 조립: 판정 규칙마다 기본 카드 제목이 있고 모두 검사 통과 (확인 불가 제외)",
     set(asm_n.FALLBACK_TITLE) == set(judge_n.RULES) - {"R-XX-00"}
     and all(asm_n.problem(t, "card_title", asm_n.known_numbers(t)) is None for t in asm_n.FALLBACK_TITLE.values()))
fz_ok = []
for d in fuzz:
    if d is None:
        continue
    dv = ver(d, policy)[0]
    jo = judge_n.main(json.dumps(dv, ensure_ascii=False))
    if jo["error_code"]:
        continue
    prep_n.main(jo["judged"], json.dumps(dv, ensure_ascii=False))
    fz_ok.append(json.loads(asm_n.main(jo["judged"], json.dumps(dv, ensure_ascii=False), "")["result"]))
case(f"결과 조립: 무작위 추출 출력 {len(fz_ok)}개 (판정 통과분) → 모두 result.schema.json 통과", fz_ok and all(res_ok(x) for x in fz_ok))

# --- T16 9회차 보정 ---
KEEP_T = "특정 계정이 사용 정책 위반으로 인해 차단된 경우, 당사는 서비스를 보호하기 위해 해당 데이터를 보관할 수 있습니다."
keep_in = lambda items, t=KEEP_T: {"retention": {"found": True, "items": items, "evidence": [{"text": t, "article": None}]}}  # noqa: E731
x, rep = ver(keep_in([]), KEEP_T)
case("근거 검증: 위반 계정 정보를 보관한다는 근거만 있고 항목이 없으면 항목을 더함 (챗GPT)",
     [i["after_withdrawal"] for i in x["fields"]["retention"]["items"]] == [True] and rep["auto_keep"]
     and judge_n.judge_field("retention", x["fields"]["retention"])[0] == "R-RE-02")
own = {"data": "부정 이용 기록", "period_text": "1년", "period_months": 12, "after_withdrawal": True, "legal_basis": None}
x, rep = ver(keep_in([own]), KEEP_T)
NAVER_T = "네이버는 부정 이용 행위를 탐지하기 위한 목적으로 개인정보를 일정기간 동안 보관하고 있습니다."
y, rep2 = ver(keep_in([], NAVER_T), NAVER_T)
case("근거 검증: 법 근거 없는 보관 항목이 이미 있거나, 계정이 끝난 뒤라는 말이 없으면 더하지 않음",
     len(x["fields"]["retention"]["items"]) == 1 and rep["auto_keep"] is None and y["fields"]["retention"]["items"] == [])
AD_T = "회사는 맞춤 서비스 제공 및 광고 게재 목적으로 개인정보를 이용합니다."
ads_in = lambda r: {"purposes": {"found": True, "evidence": [{"text": AD_T, "article": None}], "items": [  # noqa: E731
    {"purpose": "광고 게재", "purpose_type": "ads", "required": None}, {"purpose": "선택 광고", "purpose_type": "ads", "required": False}]},
    "ads_marketing": {"found": True, "evidence": [{"text": AD_T, "article": None}],
                      "personalized_ads": {"provided": True, "required": r}, "marketing_messages": {"provided": None, "required": None, "channels": []}}}
reqs = lambda r: [i["required"] for i in ver(ads_in(r), AD_T)[0]["fields"]["purposes"]["items"]]  # noqa: E731
case("근거 검증: 맞춤형 광고가 필수면 비워 둔 광고 목적도 필수로, (선택) 목적은 그대로", reqs(True) == [True, False] and reqs(False) == [None, False])

# --- 영상·빈 입력 ---
case("영상: 준비 중 코드", run(video_n.main())["error_code"] == "VIDEO_NOT_READY")
case("빈 입력: EMPTY_INPUT", run(empty_n.main())["error_code"] == "EMPTY_INPUT")

# --- 에러 응답이 계약(docs/result.schema.json)에 맞는지 ---
codes = ["EMPTY_INPUT", "NOT_A_POLICY", "INSUFFICIENT_POLICY", "FETCH_FAILED", "UNREADABLE", "TOO_LONG",
         "INTERNAL", "VIDEO_NOT_READY", "", "SOMETHING_ELSE"]
outs = [json.loads(err_n.main(c)["result"]) for c in codes]
try:
    import jsonschema
    res_schema = json.load(open(os.path.join(ROOT, "docs", "result.schema.json"), encoding="utf-8"))
    v = jsonschema.Draft202012Validator({"$defs": res_schema["$defs"], "$ref": "#/$defs/error"})
    bad = [o for o in outs if list(v.iter_errors(o))]
    case("에러 응답: 모든 코드가 result.schema.json 통과", not bad)
except ImportError:
    print("(jsonschema 없음: 스키마 검증 건너뜀. pip install -r requirements.txt)")
case("에러 응답: 내부 코드는 INTERNAL로", outs[7]["error"]["code"] == "INTERNAL" and "영상" in outs[7]["error"]["message"])
case("에러 응답: 모르는 코드는 INTERNAL로", outs[9]["error"]["code"] == "INTERNAL")
api = open(os.path.join(ROOT, "docs", "api.md"), encoding="utf-8").read()
case("에러 응답: 문구가 docs/api.md 표와 같음", all(m in api for m in err_n.MESSAGES.values()))

fails = [n for n, ok in results if not ok]
for n, ok in results:
    print(("통과 " if ok else "실패 ") + n)
print(f"{len(results) - len(fails)}/{len(results)} 통과")
sys.exit(1 if fails else 0)
