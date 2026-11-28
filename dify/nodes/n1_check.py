# Dify 코드 노드: [1] 입력 검사
# 입력 변수: source_text, consent_ui, error_code, source_type  ← [1] 원문 합치기(변수 집계) 노드의 각 그룹
# 출력 변수: source_text, consent_ui, source_type, error_code (모두 String)
#
# 여기서 정규화한 source_text가 **이후 모든 노드가 쓰는 유일한 원문**이다.
# T07 근거 검증도 이 텍스트와 대조하므로, 정규화 방식을 바꾸면 T07도 같이 확인할 것.
import re

# 처리 한도 (임시값). 긴 약관 테스트 결과를 보고 docs/dify-nodes.md 와 함께 조정한다.
MAX_CHARS = 60000

# 이 단어들 중 서로 다른 것이 MIN_KEYWORDS개 이상 있어야 약관·처리방침으로 본다 (URL·텍스트 입력만)
POLICY_KEYWORDS = [
    "개인정보", "수집", "이용", "동의", "약관", "처리방침", "제3자", "보유", "파기",
    "위탁", "철회", "목적", "회원", "탈퇴",
]
# 영어 처리방침용 (한국어 요청 정보 없이 받으면 해외 앱은 영어판을 주는 경우가 있음, 2026-11-29 CapCut)
POLICY_KEYWORDS_EN = [
    "privacy", "personal information", "personal data", "collect", "share", "third part",
    "retain", "retention", "consent", "opt out", "cookie", "delete",
]
MIN_KEYWORDS = 4

_ZERO_WIDTH = dict.fromkeys(map(ord, "​‌‍﻿"), None)


def normalize(text: str) -> str:
    t = (text or "").replace("\r\n", "\n").replace("\r", "\n")
    t = t.replace(" ", " ").replace("　", " ").translate(_ZERO_WIDTH)
    t = "\n".join(line.rstrip() for line in t.split("\n"))
    t = re.sub(r"\n{3,}", "\n\n", t)
    return t.strip()


def main(source_text: str, consent_ui: str, error_code: str, source_type: str) -> dict:
    out = {"source_text": "", "consent_ui": consent_ui or "", "source_type": source_type or "text",
           "error_code": error_code or ""}
    if out["error_code"]:
        return out

    text = normalize(source_text)
    if not text:
        out["error_code"] = "EMPTY_INPUT" if source_type == "text" else "UNREADABLE"
        return out
    if len(text) > MAX_CHARS:
        out["error_code"] = "TOO_LONG"
        return out
    # 이미지는 LLM이 이미 약관 화면인지 판단했다 (동의 화면은 글이 짧아 키워드 기준이 맞지 않음)
    if source_type in ("url", "text"):
        lower = text.lower()
        hits = max(sum(1 for k in POLICY_KEYWORDS if k in text),
                   sum(1 for k in POLICY_KEYWORDS_EN if k in lower))
        if hits < MIN_KEYWORDS:
            out["error_code"] = "NOT_A_POLICY"
            return out

    out["source_text"] = text
    return out
