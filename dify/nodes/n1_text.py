# Dify 코드 노드: [1] 원문 확보 - 텍스트
# 입력 변수: text (Start.text)
# 출력 변수: source_text, consent_ui, error_code, source_type (모두 String)
# 정규화·길이·약관 여부 검사는 [1] 입력 검사 노드에서 한 번에 한다.


def main(text: str) -> dict:
    return {
        "source_text": text or "",
        "consent_ui": "",
        "error_code": "",
        "source_type": "text",
    }
