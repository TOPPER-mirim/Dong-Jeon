"""dify/nodes/*.py 코드 노드 테스트. 레포 루트에서: python dify/nodes/test_nodes.py
Dify에 붙여 넣기 전에, 그리고 노드 코드를 고친 뒤에 실행한다.
"""
import importlib.util
import json
import os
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
case("이미지 여러 장: 겹친 글자가 9자 이하면 우연일 수 있어 잇지 않음",
     len(run(img_n.main([page("제1조 개인정보를 수집합니다"), page("수집합니다 그리고 보관합니다")]))["source_text"].split("\n")) == 2)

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
