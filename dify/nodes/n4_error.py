# Dify 코드 노드: [4] 에러 응답
# 입력 변수: error_code ([1] 입력 검사의 error_code)
# 출력 변수: result (String) → 에러용 끝(End) 노드의 출력 변수 result 로 연결
# 형식: docs/api.md 4절, docs/mock/result_error.json
import json

MESSAGES = {
    "EMPTY_INPUT": "분석할 약관을 넣어 주세요.",
    "NOT_A_POLICY": "약관이나 동의 화면을 찾지 못했어요. 가입 동의 화면이 보이게 다시 캡처해 주세요.",
    "INSUFFICIENT_POLICY": "약관 내용이 너무 짧아서 판단하기 어려워요. 처리방침 전체 링크를 넣어 주세요.",
    "FETCH_FAILED": "링크를 열 수 없어요. 처리방침 내용을 복사해서 텍스트로 넣어 주세요.",
    "UNREADABLE": "글자가 잘 보이지 않아요. 화면을 확대해서 다시 캡처해 주세요.",
    "TOO_LONG": "약관이 너무 길어요. 개인정보 처리방침 부분만 넣어 주세요.",
    "INTERNAL": "잠시 문제가 생겼어요. 조금 뒤에 다시 시도해 주세요.",
}

# 계약(docs/api.md)에 없는 워크플로우 내부 코드 → (계약 코드, 안내 문구)
INTERNAL_ALIASES = {
    "VIDEO_NOT_READY": ("INTERNAL", "영상 분석은 아직 준비 중이에요. 화면을 캡처해서 올려 주세요."),
}


def main(error_code: str) -> dict:
    code = error_code or "INTERNAL"
    if code in INTERNAL_ALIASES:
        code, message = INTERNAL_ALIASES[code]
    elif code in MESSAGES:
        message = MESSAGES[code]
    else:
        code, message = "INTERNAL", MESSAGES["INTERNAL"]
    result = {"schema_version": "1.0", "status": "error", "error": {"code": code, "message": message}}
    return {"result": json.dumps(result, ensure_ascii=False)}
