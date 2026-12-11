# 동전 — 동의하기 전에, 동전!

> 청소년을 위한 AI 약관 이해 도우미 · 2026 전국 청소년 AI 경진대회 · Topper 팀

**바로 써 보기: https://dongjeon.vercel.app**

앱에 가입하기 전, 약관·개인정보 동의 화면을 캡처하거나 링크·텍스트로 넣으면
AI가 개인정보보호위원회 「개인정보 처리방침 작성지침」을 기준으로 읽고 **쉬운 말과 신호등 색**으로 알려 줘요.

| 한눈에 보는 요약 | 이건 꺼도 돼요 | 비슷한 앱과 비교 |
|:---:|:---:|:---:|
| <img src="docs/images/summary.png" width="240" alt="종합 위험도, 3줄 요약, 꼭 알아야 할 것을 보여주는 요약 화면"> | <img src="docs/images/can-off.png" width="240" alt="꺼도 되는 선택 항목과 AI 추천 이유를 보여주는 화면"> | <img src="docs/images/compare.png" width="240" alt="수집 항목 수와 제3자 제공 업체 수를 같은 종류 앱 평균과 비교한 화면"> |

<sub>화면은 가상의 쇼핑 앱 "OO마켓" 예시예요.</sub>

## 왜 만들었나요

청소년의 95.7%는 개인정보 보호가 중요하다고 생각하지만, 동의 내용을 확인하는 청소년은 47.7%뿐이에요
(개인정보보호위원회, 「2025년 개인정보보호 및 활용조사」).
더 긴 설명이 아니라 **더 쉬운 이해**가 필요하다고 생각했어요.

## 주요 기능

- **3줄 요약과 신호등**: 개인정보 항목 10가지를 보통(파랑)·주의(노랑)·위험(빨강)·확인 불가(회색)로 보여줘요.
- **근거 보기**: 판정마다 약관 원문 문장과 관련 법 조항을 함께 보여줘요. 원문에서 찾지 못하면 추측하지 않고 "확인 불가"로 표시해요.
- **이건 꺼도 돼요**: 끄고도 가입할 수 있는 선택 항목을 골라 주고, 꺼 두면 좋은 항목과 이유를 알려 줘요.
- **비슷한 앱과 비교**: 미리 분석한 같은 종류 앱의 평균과 비교해요.
- **플로팅 버튼 (안드로이드)**: 가입 화면 위에서 바로 캡처하거나 녹화해서 분석해요.
- **기록·둘러보기**: 내가 분석한 앱과 미리 분석해 둔 앱 35개를 다시 볼 수 있어요.

## 어떻게 판단하나요

AI는 읽고 쓰기만 하고, **판정은 정해진 규칙(코드)** 이 해요.

| 단계 | 담당 | 하는 일 |
|---|---|---|
| 1. 원문 확보 | AI·코드 | 캡처 화면의 글자를 옮겨 적거나 링크에서 본문을 가져와요 |
| 2. 항목 추출 | AI | 개인정보 항목 10가지를 정해진 형식으로 뽑아요 |
| 3. 근거 검증 | 코드 | AI가 댄 근거 문장이 원문에 정말 있는지 대조하고, 없으면 버려요 |
| 4. 신호등 판정 | 코드 | 규칙 31개로 색을 정해요. 같은 입력이면 항상 같은 결과가 나와요 |
| 5. 쉬운 말 요약 | AI | 정해진 판정을 청소년 눈높이의 말로 바꿔요 |

규칙은 [prompts/rules.md](prompts/rules.md)에 있고, 관련 법 조항은 2026-12-11에 법률 검토를 받아 고쳤어요.

### 사용 기술

| 기술 | 쓰는 곳 |
|---|---|
| Flutter | 안드로이드 앱과 웹 (같은 코드) |
| Dify | AI 분석 워크플로우 |
| Claude | 항목 추출(Sonnet 5.5), 글자 옮겨 적기·요약(Haiku 5.5) |
| Vercel | 웹 배포 |
| Python | 앱 일괄 분석, 정확도 평가 |

## 정확도

약관 원문으로 만든 정답과 AI 결과를 비교했어요 (9회차, 2026-12-11).

| 기준 | 사실 일치율 | 신호등 일치율 |
|---|---|---|
| 전체 17개 앱, 137개 항목 | **95.6%** | **96.4%** |
| 같은 7개 앱: 처음 → 지금 | 46% → 97% | 51% → 97% |
| 처음 보는 앱 10개 (8회차, 개선에 쓰기 전) | 83% | 90% |

- **정답**: 7개 앱은 팀원이, 10개 앱은 AI 3회 독립 판정의 다수결로 만들었어요. 다수결 정답 중 8칸은 사람 확인이 남았어요.
- **한계**: 10개 항목 모두 85% 이상이 목표인데 보유 기간과 맞춤형 광고는 아직 82%예요. 채점 기준을 맞추면서 정답 일부를 고쳤고, 고친 내용은 회차 기록에 남겼어요.
- 회차별 기록은 [data/eval/rounds.md](data/eval/rounds.md), 채점 방법은 [docs/eval.md](docs/eval.md)에 있어요.

## 개인정보를 이렇게 지켜요

- 로그인과 회원가입이 없어요.
- 캡처하기 전에 이름·전화번호를 가리라고 안내해요.
- 앱 이름·날짜·판정 결과만 기기에 저장하고, 캡처 이미지·영상·링크는 기기에 저장하지 않아요.
- 모든 결과에 분석 날짜와 "법률 자문이 아님"을 표시해요.

## 진행 상황 (2026-12-11)

| 묶음 | 이슈 | 상태 |
|---|---|---|
| A. 분석 기준 | T01–T04 | ✅ 완료 |
| B. Dify 워크플로우 | T05–T09 | ✅ 완료 (Claude로 교체) |
| C. 데이터 파이프라인 | T10, T12–T14 | ✅ 앱 40개 분석, 그중 비교할 종류가 있는 35개를 앱에 넣음 |
| D. 정확도 평가 | T11, T15, T16 | 🔄 9회차까지 개선, 10개 항목 중 8개가 목표 85% 달성 |
| E–F. 앱 기반·분석 화면 | T17–T23 | ✅ 완료 |
| G. 기록·둘러보기 | T24, T25 | ✅ 완료 |
| H–I. 플로팅 캡처·녹화 | T26–T30 | 🔄 구현 완료, 실기기에서 전체 흐름 확인 남음 |
| J. 배포 | T31, T32 | 🔄 웹 배포 완료. 아이폰·PC 확인과 APK 배포·시연 준비 남음 |
| K. 선택 (Softr 페이지) | T33 | ⏸ 하지 않음 (웹도 Flutter로 만듦) |
| L. 대회 피드백·최종 디자인 | T34–T43 | 🔄 법 조항 표시, 끄기 추천, 분석 결과 재사용, 결과 화면 3개 최종 디자인 반영. 남은 화면 디자인 진행 중 |

묶음 설명과 완료 기준은 [docs/bundles.md](docs/bundles.md).

## 팀 Topper

| 이름 | 역할 |
|---|---|
| 오세영 | 발표, 백엔드 |
| 조유진 | 프론트 |
| 조은지 | 디자인 |
| 최서현 | 디자인 |

## 개발에 참여한다면

작업 규칙, 시스템 구성, 서비스 원칙은 [CLAUDE.md](CLAUDE.md)에 있어요. 사람도 에이전트도 작업 전에 먼저 읽어 주세요.
API 키와 서명 키는 절대 커밋하지 않아요.

## 폴더 구조

```
issues/    이슈 원본(.md)과 GitHub 등록 스크립트
app/       Flutter 앱
dify/      Dify 워크플로우 DSL 백업
prompts/   추출 스키마, 항목 정의, 용어·few-shot, 판정 규칙
data/      사전 분석·정답 데이터, 정확도 기록, 스크립트
docs/      API 계약, 목업, 디자인 매핑, 배포 방법, 묶음 안내
```

## 자주 쓰는 명령

### 앱

```bash
cd app
flutter pub get
flutter run --dart-define=USE_MOCK=true   # AI를 부르지 않고 예시 결과로 실행
flutter test
```

실제 분석 연결은 [app/README.md](app/README.md), 웹 배포는 [docs/deploy.md](docs/deploy.md)를 보세요.

### 분석 기준·데이터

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
