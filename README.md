# 동전 — 동의하기 전에, 동전!

청소년이 앱 가입 전 약관·개인정보 동의 화면을 캡처하거나 링크·텍스트로 넣으면, AI가 개인정보보호위원회
「개인정보 처리방침 작성지침」 기준으로 분석해 **3줄 요약 + 신호등 카드 + "이건 꺼도 돼요" + 동종 앱 비교**를 보여주는 서비스입니다.

2026 전국 청소년 AI 경진대회 · Topper 팀

> 작업 규칙, 시스템 구성, 서비스 원칙은 [CLAUDE.md](CLAUDE.md)에 있어요. 사람도 에이전트도 작업 전에 먼저 읽어 주세요.

## 진행 상황

| 묶음 | 이슈 | 상태 |
|---|---|---|
| A. 분석 기준 | T01–T04 | 산출물 반영 완료 (계약 검사 통과) |
| B. Dify 워크플로우 | T05–T09 | 완료 (T05–T09, 텍스트·URL·이미지 정상 결과 확인) |
| C. 데이터 파이프라인 | T10, T12–T14 | catalog 생성 (정상 결과 30개, 카테고리마다 5개 이상). 남은 것: 구글 시트 만들기, 보류 4개 |
| D. 정확도 평가 | T11, T15, T16 | 양식·가이드·평가 스크립트 완료, T16 5회차까지 개선 (정답 있는 앱 7개 기준 사실 일치율 70%, 목표 85%) |
| E–F | T17–T23 | T23 동종 앱 비교까지 main 반영 |
| G. 기록·둘러보기 | T24, T25 | 완료 (main 반영) |
| H. 플로팅 캡처 | T26, T27, T30 | T26·T27 완료, T30은 캡처 → 분석 연결까지 main 반영 (녹화 연결은 I와 함께 진행 중) |
| I. 화면 녹화·영상 분석 | T28, T29 | T28 녹화·T29 영상 입력 main 반영, 녹화 → 분석 연결 진행 중 (브랜치 `t30-recording-connect`) |
| J. 배포 | T31, T32 | 대기 |
| K. 선택 | T33 | 대기 |
| 피드백 반영 | T34, T35, T37 | 완료 (법 조항 표시·특이사항 부각·분석한 앱 재사용) |
| | T36 | 끄기 추천 규칙 초안 작성, 구현 대기 |

묶음 설명과 완료 기준은 [docs/bundles.md](docs/bundles.md).

## 폴더 구조

```
issues/    이슈 원본(.md)과 GitHub 등록 스크립트
app/       Flutter 앱
dify/      Dify 워크플로우 DSL 백업
prompts/   추출 스키마, 항목 정의, 용어·few-shot, 판정 규칙
data/      사전 분석·정답 데이터와 스크립트
docs/      API 계약, 목업, 디자인 매핑, 묶음 안내
```

## 자주 쓰는 명령

```bash
pip install -r requirements.txt
python data/scripts/check_contract.py   # 계약 파일끼리 맞는지 검사 (스키마·목업·규칙)
python data/scripts/test_judge.py       # 신호등 판정 규칙 테스트 (rules_cases.json)
python data/scripts/judge.py 결과.json  # 추출 결과 하나를 판정 (Dify 노드와 같은 코드)
python data/scripts/build_mocks.py      # docs/mock/ 목업 다시 만들기
python dify/nodes/test_nodes.py         # Dify 코드 노드 테스트
python dify/sync_dsl.py                 # Dify에서 내보낸 .ifpkg → dify/dongjeon.yml (비밀 정보·코드 일치 검사)
python data/scripts/build_extract_prompt.py               # T06 추출 프롬프트 다시 만들기
python data/scripts/validate_extracted.py 결과.json [원문.txt]  # Dify 추출 결과 스키마 검사·요약
python data/scripts/verify_evidence.py 결과.json 원문.txt     # T07 근거 검증 (Dify 노드와 같은 코드)
python data/scripts/check_result.py 결과.json              # T09 최종 결과가 계약에 맞는지 (스키마·용어·글자 수)
python data/scripts/check_apps.py                         # T10 apps.csv 처리방침 URL 확인
python data/scripts/batch_analyze.py --dry-run            # T12 일괄 분석 (DIFY_API_KEY 환경 변수 필요)
python data/scripts/test_compare.py                       # T13 비교 문구 규칙 테스트
python data/scripts/export_catalog.py                     # T14 data/catalog.json 만들기
python data/scripts/evaluate.py --note "바꾼 것"          # T15 정답 vs AI 항목별 일치율 (data/eval/에 회차 저장)
python data/scripts/evaluate.py --agreement              # T11 두 사람이 채운 정답 비교
./issues/create_issues.sh OWNER/REPO    # issues/*.md 를 GitHub 이슈로 등록 (gh CLI 필요)
```
