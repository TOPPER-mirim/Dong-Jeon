"""T06 항목 추출 프롬프트(prompts/extract_prompt.md)를 만든다.
지시문(prompts/extract_rules.md) + 항목 정의(fields.md) + 용어 구분(terms.md) + 예시(fewshot.md)를 이어 붙인다.

레포 루트에서:
  python data/scripts/build_extract_prompt.py          # 다시 만들기
  python data/scripts/build_extract_prompt.py --check  # 최신인지 확인만 (check_contract.py가 호출)

fields.md / terms.md / fewshot.md / extract_rules.md 를 고치면 다시 만들고, Dify의 [2] 항목 추출 노드 SYSTEM에 새로 붙여 넣는다.
"""
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
P = lambda *a: os.path.join(ROOT, *a)  # noqa: E731
OUT = P("prompts", "extract_prompt.md")
FENCE = "~~~~~~"  # 참고 문서 안의 ``` 와 겹치지 않게


def read(*a):
    return open(P(*a), encoding="utf-8").read().strip()


USER = """app_name: {{app_name}}
source_type: {{source_type}}
consent_ui: {{consent_ui}}
source_text:
{{source_text}}"""

RETRY_USER = USER + """

앞에서 네가 낸 출력을 JSON으로 읽지 못했다: {{retry_hint}}
이번에는 근거를 항목당 최대 2개로 줄이고, 출력 틀의 키만 써서 JSON 하나만 출력해."""


def build():
    system = "\n\n".join([
        read("prompts", "extract_rules.md"),
        "# 참고 1. 항목 정의 (prompts/fields.md)\n\n" + read("prompts", "fields.md"),
        "# 참고 2. 용어 구분 (prompts/terms.md)\n\n" + read("prompts", "terms.md"),
        "# 참고 3. 예시 (prompts/fewshot.md)\n\n" + read("prompts", "fewshot.md"),
    ])
    return f"""# 항목 추출 프롬프트 (T06, `[2] 항목 추출` LLM 노드)

> ⚠️ 자동 생성 파일이다. 직접 고치지 말고 `prompts/extract_rules.md`, `fields.md`, `terms.md`, `fewshot.md`를 고친 뒤
> `python data/scripts/build_extract_prompt.py`로 다시 만든다.

- 모델: Gemini Flash 계열, 온도 0, 최대 토큰 16384에서 시작 (플러그인 에러가 나면 8192)
- 출력은 `dify/nodes/n2_extract_parse.py`가 파싱·정리한다.
- Dify에 넣는 법: 아래 SYSTEM 블록 안의 내용을 SYSTEM에, USER 블록을 USER에 붙여 넣고,
  `{{{{…}}}}` 자리는 지우고 같은 이름의 변수를 `/`로 골라 넣는다 (`docs/dify-nodes.md` T06).

## SYSTEM

{FENCE}
{system}
{FENCE}

## USER

{FENCE}
{USER}
{FENCE}

## 재시도 USER (`[2] 항목 추출 - 재시도` 노드, SYSTEM은 위와 같음)

{FENCE}
{RETRY_USER}
{FENCE}
"""


if __name__ == "__main__":
    text = build()
    if "--check" in sys.argv:
        cur = open(OUT, encoding="utf-8").read() if os.path.exists(OUT) else ""
        if cur != text:
            print("prompts/extract_prompt.md 가 최신이 아님: python data/scripts/build_extract_prompt.py")
            sys.exit(1)
        print("extract_prompt.md 최신")
        sys.exit(0)
    open(OUT, "w", encoding="utf-8", newline="\n").write(text)
    print(f"생성: prompts/extract_prompt.md ({len(text):,}자)")
