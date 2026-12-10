# 동전 (동의하기 전에, 동전!) — 에이전트용 프로젝트 안내

> 이 파일은 사람과 AI 에이전트(Claude Code 등)가 작업 전에 읽는 공통 맥락입니다.
> 다른 에이전트를 쓴다면 같은 내용을 `AGENTS.md`로 복사해 두세요.

## 프로젝트 한 줄 요약

청소년이 앱 가입 전 약관·개인정보 동의 화면을 캡처/녹화하거나 링크·텍스트로 넣으면, AI가 개인정보보호위원회
「개인정보 처리방침 작성지침」 기준으로 분석해 **3줄 요약 + 신호등 카드 + "이건 꺼도 돼요" + 동종 앱 비교**를 보여주는 앱.
(2026 전국 청소년 AI 경진대회, Topper 팀)

## 시스템 구성 (직접 만드는 서버 없음)

```
[Flutter 앱 (Android)]
  ├─ 플로팅 버튼: 캡처 / 화면 녹화
  ├─ 화면: 홈, 로딩, 결과(요약·꺼도 돼요·비교), 기록, 다른 앱 둘러보기
  └─ 기기 저장: 분석 기록
        │  이미지/영상/URL/텍스트
        ▼
[Dify 워크플로우 (Claude, dify/dongjeon_claude.yml)] ──▶ 결과 JSON (docs/api.md 계약)
        ▲
[일괄 분석 스크립트] data/scripts/batch_analyze.py : 앱 30여 개 일괄 분석 → 카테고리 평균 → 앱에 JSON으로 배포
        ▲ CSV 주고받기
[구글 시트] : 앱 목록·결과·정답을 보고 공유하는 곳
```

- **Dify** = 백엔드. 단계: 입력 판별 → 원문 확보 → 항목 추출 → 근거 검증 → 신호등 판정 → 요약 생성
- **Flutter** = 모든 화면 + 플로팅 버튼. 같은 코드를 **웹으로도 빌드해 서비스 URL 제공** (T31)
- **일괄 분석 스크립트** = 앱 30여 개 사전 분석 (`batch_analyze.py`), 카테고리 평균·catalog (`export_catalog.py`). 원본 데이터는 레포 `data/`
- **구글 시트** = 앱 목록·결과·카테고리 평균·정답을 사람이 보고 채우는 곳. 레포와 CSV로 주고받는다 (`docs/sheet-schema.md`)
- **Softr** = (선택) 사전 분석 앱 공개 페이지만 (T33). 기획서와 달리 메인 화면은 Softr로 만들지 않음

## 결정 사항 (기획서와 달라진 점)

- **Figma가 최종 기준.** 시스템 구성도 등 다른 자료와 다르면 Figma를 따른다 (예: 보통 = 파랑).
- **남은 작업은 모두 개발 2인이 진행.** 화면도 개발이 Flutter로 구현한다.
- 플로팅 메뉴의 **화면 녹화 + 영상 분석**을 범위에 포함 (T28, T29).
- **분석 모델은 Claude** (2026-12-10, T16). 추출 Sonnet 5.5, 옮겨 적기·요약 Haiku 5.5. 같은 7개 정답 앱에서 Gemini 70% → Claude 76%. 기존 Gemini 워크플로우는 `dify/dongjeon.yml`로 남겨 둔다. Claude 복제본을 수정하면 `python dify/sync_dsl.py --out dify/dongjeon_claude.yml`.
- **Zapier는 쓰지 않는다** (2026-11-30). 무료 플랜은 2단계 Zap까지이고 Dify 호출에 필요한 Webhooks가 유료라, 일괄 분석을 스크립트로 한다. 이유와 출처는 `docs/batch-analyze.md`.

## 디자인

- Figma fileKey `YBS6VUBTiuROyJnzevQhbO`. 화면·컴포넌트별 node ID는 **`docs/design-map.md`**.
- UI 이슈를 잡으면 해당 node를 Figma MCP(`get_design_context`, `get_screenshot`)로 먼저 확인한다.
- 등급 색: 보통 = 파랑, 주의 = 노랑, 위험 = 빨강, 확인 불가 = 회색.

## 폴더 구조

```
CLAUDE.md              이 파일 (에이전트 공통 맥락)
README.md              사람용 소개 + 진행 상황
requirements.txt       data/scripts 실행용 Python 패키지
.github/ISSUE_TEMPLATE 이슈 템플릿
issues/                T01~T33 이슈 원본(.md, milestone 포함) + create_issues.sh (GitHub 등록)
app/                   Flutter 앱 (E~J 묶음)
dify/                  Dify 워크플로우 DSL(.yml) 내보내기 백업 (B 묶음)
  nodes/                 코드 노드 소스 (파일 하나 = 노드 하나, Dify에 통째로 붙여 넣음) + test_nodes.py
  sync_dsl.py            Dify가 내보낸 .ifpkg에서 dongjeon.yml 꺼내기 + 비밀 정보·코드 일치 검사
prompts/               [A] 추출 스키마·항목 정의·용어·few-shot·판정 규칙
  schema.json            T01 추출 스키마        fields.md   T01 항목 정의·홈 문구
  terms.md, fewshot.md   T03 용어 구분·예시
  rules.md, rules_cases.json  T04 판정 규칙·테스트 케이스
  transcribe_prompt.md   T05 캡처 화면 옮겨 적기 프롬프트
  extract_rules.md       T06 항목 추출 지시문 (사람이 고치는 원본)
  summary_prompt.md      T09 요약·카드 제목·끄기 설명 프롬프트 (용어 표·글자 수는 dify/nodes/n4_assemble.py와 같아야 함)
  extract_prompt.md      T06 붙여 넣기용 전체 프롬프트 (자동 생성: build_extract_prompt.py, 직접 고치지 않음)
  examples/              OO마켓 예시 약관 원문 + 손으로 채운 추출 결과
data/                  앱 목록·정답·정확도 결과(CSV), 사전 분석 JSON (C·D 묶음)
  apps.csv               T10 분석할 앱 목록 (구글 시트 apps 탭 스냅샷, 열 정의 docs/sheet-schema.md)
  policies/              URL로 못 읽는 앱의 처리방침 본문 (<app_id>.txt, fetch=file)
  results/, results.csv  T12 일괄 분석 결과 (batch_analyze.py가 씀)
  catalog.json           T14 앱에 넣는 사전 분석 데이터 (export_catalog.py가 만듦)
  sources/               일괄 분석이 Dify에 보낸 원문 (fetch=local). 정답 작성 때 이 본문을 본다
  golden.csv             T11 정답 (앱 × 10항목, 작성법 docs/golden-guide.md)
  eval/                  T15 회차별 평가 결과 + rounds.md (evaluate.py가 씀)
  scripts/               judge.py(규칙 판정, 로직은 dify/nodes/n3_judge.py), test_judge.py, build_mocks.py(목업 생성), check_contract.py(계약 검사),
                         build_extract_prompt.py(T06 프롬프트 생성), validate_extracted.py(Dify 추출 결과 검사),
                         verify_evidence.py(T07 근거 검증을 로컬에서, 로직은 dify/nodes/n3_verify.py),
                         check_result.py(T09 Dify 최종 결과 계약 검사),
                         policy_fetch.py·check_apps.py(T10 처리방침 URL 확인), batch_analyze.py(T12 일괄 분석),
                         compare.py·test_compare.py(T13 비교 문구 규칙), export_catalog.py(T14 catalog 만들기),
                         evaluate.py·test_evaluate.py(T15 정확도 평가),
                         video_frames.py·test_video_frames.py(T29 녹화 영상 → 장면 고르기, 앱 app/lib/floating/frame_select.dart의 기준 구현)
docs/                  [A] API 계약, 디자인 매핑, 묶음 안내
  api.md, result.schema.json  T02 결과 계약
  mock/                  T02 목업 (ok / unknown / error / 스트리밍 이벤트) + T14 catalog 목업
  catalog.schema.json    T14 catalog 형식
  sheet-schema.md, batch-analyze.md, compare-rules.md  C 묶음 (시트 구조, 일괄 분석, 비교 문구 규칙)
  golden-guide.md, eval.md                       D 묶음 (정답 작성 가이드, 평가 기준)
  dify-nodes.md          B 묶음 노드 구성 (Dify에서 이대로 만듦)
  video-input.md         T29 영상 입력 방법 결정 (B+: 앱이 장면만 골라 images로)
  deploy.md              T31 웹 빌드·배포 (Netlify, 웹 전용 키)
  bundles.md, design-map.md
```

Dify 코드 노드는 레포의 `dify/nodes/*.py`를 먼저 고치고 `python dify/nodes/test_nodes.py`를 통과시킨 뒤 Dify에 붙여 넣는다.

계약 파일(`prompts/`, `docs/api.md`, `docs/mock/`)을 고친 뒤에는 `python data/scripts/check_contract.py`를 실행해 통과를 확인한다.
판정 규칙을 고쳤으면 `python data/scripts/build_mocks.py`로 목업도 다시 만든다.
`fields.md`·`terms.md`·`fewshot.md`·`extract_rules.md`를 고쳤으면 `python data/scripts/build_extract_prompt.py`로 추출 프롬프트를 다시 만들고 Dify `[2] 항목 추출` 노드에 붙여 넣는다 (계약 검사가 낡은 프롬프트를 잡아낸다).

## 핵심 계약 파일 (작업 전 반드시 확인)

- `prompts/schema.json` — 10개 추출 항목 JSON 스키마 (T01)
- `docs/api.md` + `docs/mock/*.json` — Dify 최종 출력 형식, 호출 방법, 진행 단계 이벤트 (T02). **앱은 이 형식만 믿고 개발한다.**
- `prompts/rules.md` — 신호등 판정 규칙과 사용자용 설명 문구 (T04)
- `data/catalog.json` — 앱에 들어가는 사전 분석 데이터 형식 (T14)

계약을 바꿔야 하면 해당 파일을 먼저 고치고, PR 설명에 "계약 변경"이라고 적는다.

## 작업 규칙

- 이슈는 마일스톤(작업 묶음) 단위로 잡는다. 묶음과 묶음 간 연결은 **`docs/bundles.md`**. 묶음을 끝내면 완료 선언 기준을 확인하고 팀에 "○ 묶음 완료"로 알린다.
- 이슈 제목의 `[Txx]` ID로 서로 참조한다 (GitHub 이슈 번호와 다를 수 있음).
- 이슈를 잡으면 자신을 Assignee로 지정하고, 브랜치는 `t21-result-summary`처럼 ID로 시작한다.
- 선행 작업이 안 끝났으면 `docs/mock/`의 목업 JSON으로 먼저 진행해도 된다.
- PR 본문에 `Closes #번호`를 적는다. 2인 팀이므로 셀프 머지 가능, 계약 파일 변경은 상대에게 알린다.
- **Dify에서 워크플로우를 수정하면 DSL(.ifpkg)을 내보내 `dify/`에 넣고 `python dify/sync_dsl.py`로 `dongjeon.yml`을 만들어 커밋한다.** 커밋 메시지에 바뀐 노드와 (측정했다면) 정확도를 적는다.
- 디자인과 다르게 구현해야 하면 PR에 이유를 적고 `docs/design-map.md`의 "디자이너에게 확인할 것"에 추가한다.
- 문서와 주석은 한국어로 쓴다.
- **에이전트는 사용자에게 항상 한국어로 답한다.** 긴 작업 중간이나 분석 결과를 정리할 때도 예외 없음 (코드·경로·기술 용어만 원문).

## 비밀 정보

- Dify API 키, Claude·Gemini 키, 앱 서명 키는 **절대 커밋하지 않는다.** 빌드 시 `--dart-define`으로 주입.
- 레포는 private 유지. 대회 종료 후 키 재발급.

## 서비스 원칙 (기능 구현 시 지킬 것)

- 모든 판정에는 약관 **원문 근거 문장(+조항 번호)**을 붙이고, 원문에서 확인되지 않으면 "확인 불가"로 표시한다 (환각 방지).
- 신호등 판정은 LLM 임의 판단이 아니라 `prompts/rules.md` 규칙으로 처리한다.
- 결과에는 **분석 날짜**와 **"법률 자문이 아님"** 문구를 항상 표시한다.
- 로그인·회원가입 없음. 캡처 전 개인정보를 가리라고 안내한다.
- 기기에는 앱 이름·날짜·판정 결과만 저장, 캡처 이미지·영상·링크는 저장하지 않는다. "이건 꺼도 돼요" 선택 상태는 저장·전송하지 않는다.
- 사용자 문구는 청소년 눈높이의 짧은 문장, "~해요"체.
- 정확도 목표: 항목별 일치율 85% 이상.
