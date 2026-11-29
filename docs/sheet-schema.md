# 구글 시트 구조 (T10)

둘러보기(Figma `43:486`), 동종 앱 비교(`56:1398`), 정답 데이터(T11), 일괄 분석(T12)이 같은 구글 시트를 쓴다.
**시트 링크는 레포에 커밋하지 않고 팀에만 공유한다.**

## 무엇이 원본인가
| 데이터 | 원본 | 시트와 주고받는 법 |
|---|---|---|
| 앱 목록 (`apps`) | **구글 시트** | 시트에서 고친 뒤 `apps` 탭을 CSV로 내려받아 `data/apps.csv`로 덮어쓰고 커밋 (스냅샷) |
| 분석 결과 (`results`) | **레포** `data/results/*.json` | `batch_analyze.py`가 만든 `data/results.csv`를 시트 `results` 탭에 가져오기(덮어쓰기) |
| 카테고리 평균 (`category_avg`) | 시트 수식 (보기용) + `export_catalog.py` (앱용) | 둘 다 같은 규칙 (아래). 앱에 들어가는 값은 `export_catalog.py`가 계산한 것 |
| 정답 (`golden`), 일치율 (`accuracy`) | 시트 | D 묶음 (T11, T15) |

일괄 분석은 스크립트로 한다 (Zapier는 쓰지 않음, 이유는 `docs/batch-analyze.md`).

## 탭과 열

### `apps` — 분석할 앱 목록 (= `data/apps.csv`)
| 열 | 값 | 설명 |
|---|---|---|
| `app_id` | 영어 소문자·숫자 (예: `kakaotalk`) | 고유 키. 파일 이름(`data/results/<app_id>.json`)에도 씀. 한 번 정하면 바꾸지 않음 |
| `app_name` | 앱 이름 | 둘러보기에 보이는 이름. 결과의 `app_name`도 이 값으로 덮어씀 |
| `category` | `sns` `shopping` `game` `study` | 둘러보기 칩(전체/SNS/쇼핑/게임/학습)과 같은 값. 결과의 `category`도 이 값으로 덮어씀 (LLM 판단보다 우선) |
| `policy_url` | 처리방침 주소 | 실제 처리방침 본문이 있는 페이지 (`check_apps.py`로 확인) |
| `fetch` | `local` `dify` `file` | 원문을 어디서 가져올지 (아래) |
| `icon` | 아이콘 이미지 주소 (선택) | 비우면 앱이 카테고리 아이콘을 씀 |
| `collected_at` | `YYYY-MM-DD` | URL을 모은 날 |
| `status` | `대기` `분석중` `완료` `실패` `보류` | `batch_analyze.py`가 바꿈. `보류` = URL·본문이 아직 준비 안 됨 (분석하지 않음) |
| `note` | 메모 | 실패 이유 등 |

`fetch` 값
- `local` (기본): 이 컴퓨터에서 페이지를 열어 글자만 뽑아 Dify에 `text`로 보낸다. 한국에서 열기 때문에 해외 접속 시 영어판이 나오는 문제(CapCut, T06)가 없다.
- `dify`: Dify에 `url`을 보내 Dify(클라우드)가 연다. 이 컴퓨터에서 열리지 않는 사이트용 (예: 게임 사이트가 막힌 PC).
- `file`: `data/policies/<app_id>.txt`의 본문을 `text`로 보낸다. 페이지를 자바스크립트로 그려서 URL로는 글자가 안 나오는 사이트용 (인스타그램, 틱톡, 밴드 등). 브라우저에서 본문을 복사해 붙여 넣는다.

### `results` — 분석 결과 요약 (= `data/results.csv`, `batch_analyze.py`가 씀)
| 열 | 설명 |
|---|---|
| `app_id` | `apps`와 같은 키 |
| `analyzed_at` | 분석 날짜 (결과의 `analyzed_at`) |
| `status` | `ok` 또는 `error` |
| `overall` | `danger` `caution` `normal` (에러면 빈칸) |
| `collected_item_count`, `third_party_count` | 결과의 `metrics` |
| `collected_found`, `third_party_found` | 해당 항목을 약관에서 찾았는지 (`true`/`false`). 평균 계산에서 못 찾은 앱은 뺀다 |
| `error_code` | 에러면 코드 |
| `result_file` | `data/results/<app_id>.json` (결과 JSON 전체) |

결과 JSON 전체는 시트 칸 크기 제한(5만 자) 때문에 시트에 넣지 않고 레포 파일로 둔다.

### `category_avg` — 카테고리 평균 (T13)
| 열 | 시트 수식 예 (`results`가 A~I열일 때) |
|---|---|
| `category` | `sns` `shopping` `game` `study` |
| `app_count` | 그 카테고리의 `ok` 결과 수 |
| `collected_item_count` | `=ROUND(AVERAGEIFS(results!E:E, results!C:C, "ok", results!G:G, TRUE, <카테고리 조건>), 1)` |
| `third_party_count` | 같은 방식, `third_party_found`가 TRUE인 행만 |

카테고리 조건은 `apps` 탭의 `category`를 `XLOOKUP`으로 붙인 보조 열로 건다. 규칙: 소수 첫째 자리 반올림, 해당 항목을 못 찾은 앱은 평균에서 뺀다 (`docs/compare-rules.md`).

### `golden` — 정답 (= `data/golden.csv`)
열: `app_id, author, field, found, value, value2, count, evidence, article, memo`. 앱마다 10줄. 채우는 법 `docs/golden-guide.md`.

### `accuracy` — 회차별 일치율
`data/eval/rounds.md` 표를 붙여 넣는다 (`evaluate.py`가 회차마다 한 줄 추가). 기준 `docs/eval.md`.

## 앱 선정 기준 (2026-11-29, 31개)
- 청소년이 많이 쓰는 앱, 카테고리마다 5개 이상.
- 처리방침 본문을 URL로 읽을 수 있는지 `python data/scripts/check_apps.py`로 확인한다.
- 이 컴퓨터에서는 게임 사이트 주소가 127.0.0.1로 막혀 있어(보호 프로그램으로 보임) 게임 앱 URL은 확인하지 못했다 → `fetch: dify`로 두고 일괄 분석에서 확인.
