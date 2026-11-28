# Dify 코드 노드: [1] 입력 없음
# [1] 입력 판별의 ELSE 갈래 (file·url·text가 모두 비어 있음)
# 입력 변수: 없음
# 출력 변수: source_text, consent_ui, error_code, source_type (모두 String)


def main() -> dict:
    return {"source_text": "", "consent_ui": "", "error_code": "EMPTY_INPUT", "source_type": "text"}
