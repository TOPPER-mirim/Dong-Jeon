# 처리방침 본문 (fetch=file)

URL로는 글자를 읽을 수 없는 앱(자바스크립트로 그리는 페이지: 인스타그램, 틱톡, 밴드, 듀오링고 등)의 처리방침 본문을 둔다.

- 파일 이름: `<app_id>.txt` (`data/apps.csv`의 `app_id`와 같게), UTF-8
- 브라우저에서 처리방침 페이지를 열고 본문을 전부 복사해 붙여 넣는다 (메뉴·광고는 빼도 되고 남아도 됨)
- 6만 자를 넘으면 Dify가 `TOO_LONG`을 낸다 → 개인정보 수집·이용·제공·보관 부분만 남긴다
- 넣은 뒤 `apps.csv`의 `status`를 `대기`로 바꾸고 `python data/scripts/check_apps.py <app_id>`로 확인
- 복사한 날짜를 `apps.csv`의 `collected_at`에 적는다 (처리방침은 바뀔 수 있음)
