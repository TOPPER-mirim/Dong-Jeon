# Dify 코드 노드: [1] 원문 확보 - 영상 (임시)
# 영상 분석 방식은 T29에서 정한다. 그 전까지는 "준비 중" 에러만 돌려준다.
# 입력 변수: 없음
# 출력 변수: source_text, consent_ui, error_code, source_type (모두 String)


def main() -> dict:
    return {
        "source_text": "",
        "consent_ui": "",
        "error_code": "VIDEO_NOT_READY",  # [4] 에러 응답에서 INTERNAL + 안내 문구로 바뀜
        "source_type": "video",
    }
