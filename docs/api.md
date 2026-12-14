# 동전 분석 API 계약 (T02) — v1.0

앱(Flutter, 웹 빌드 포함)은 **이 문서와 `docs/mock/`만 보고** 개발한다. Dify 워크플로우(B 묶음)는 이 형식대로 결과를 내야 한다.

| 파일 | 내용 |
|---|---|
| `docs/result.schema.json` | 결과 JSON 스키마 (앱 모델·목업 검증용) |
| `prompts/schema.json` | 결과 안 `extracted`의 스키마 (T01) |
| `prompts/rules.md` | 등급·이유·안내 문구가 정해지는 규칙 (T04) |
| `docs/mock/result_ok.json` | 정상 결과. **Figma 결과 화면 3탭과 같은 값** |
| `docs/mock/result_unknown.json` | 확인 불가가 많은 결과 (짧은 처리방침) |
| `docs/mock/result_error.json` | 에러 결과 |
| `docs/mock/stream_events.txt` | 로딩 화면용 스트리밍 이벤트 예시 |
| `docs/catalog.schema.json`, `docs/mock/catalog.json` | 사전 분석 catalog 형식과 목업 (7절, T14) |
| `docs/compare-rules.md` | 동종 앱 비교 탭 배지·한 줄 요약 규칙 (T13) |

목업을 다시 만들려면 `python data/scripts/build_mocks.py`.

---

## 1. 호출 방법

### 1-1. 공통
- 기본 주소: Dify Cloud면 `https://api.dify.ai/v1` (직접 설치했으면 그 주소)
- 헤더: `Authorization: Bearer $DIFY_API_KEY` — 키는 워크플로우 앱의 "API 접근"에서 발급. **코드·레포에 넣지 않고** 빌드 시 `--dart-define`으로 주입
- `user`: 기기마다 한 번 만든 무작위 문자열 (예: `device-3f9a…`). 이름·전화번호 등 개인정보를 넣지 않는다.

### 1-2. 파일 올리기 (이미지·영상일 때만)
파일 **한 개당 한 번씩** 올리고, 받은 `id`를 1-3의 `upload_file_id`에 넣는다. 캡처가 3장이면 3번 올린다.
```bash
curl -X POST "$DIFY_BASE/files/upload" \
  -H "Authorization: Bearer $DIFY_API_KEY" \
  -F "file=@capture1.png;type=image/png" \
  -F "user=device-3f9a"
# 응답 예: {"id": "72fa9618-...", "name": "capture1.png", "size": 123456, "extension": "png", "mime_type": "image/png", ...}
```

### 1-3. 워크플로우 실행
```bash
curl -N -X POST "$DIFY_BASE/workflows/run" \
  -H "Authorization: Bearer $DIFY_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "inputs": {
      "images": [
        { "type": "image", "transfer_method": "local_file", "upload_file_id": "72fa9618-..." },
        { "type": "image", "transfer_method": "local_file", "upload_file_id": "8b0c1d22-..." }
      ],
      "app_name": ""
    },
    "response_mode": "streaming",
    "user": "device-3f9a"
  }'
```

**Start 노드 입력 변수** (B 묶음 T05가 이 이름으로 만든다)
| 변수 | 타입 | 내용 |
|---|---|---|
| `images` | 파일 목록 (선택) | 캡처 이미지 **1~10장**, `type: image`. **화면 위→아래 순서대로** 넣는다 (긴 약관은 스크롤하며 여러 장) |
| `video` | 파일 (선택) | **앱은 쓰지 않는다.** 녹화 영상은 앱이 장면 1~10장으로 골라 `images`로 보낸다 (T29, `docs/video-input.md`). 영상을 직접 보내면 "준비 중" 에러. Dify의 실제 변수 이름은 `media` |
| `url` | 텍스트 (선택) | 처리방침 링크 |
| `text` | 긴 텍스트 (선택) | 붙여넣은 약관. Dify 변수의 최대 길이를 충분히 크게 설정할 것 |
| `app_name` | 텍스트 (선택) | 사용자가 아는 앱 이름 |

`images`, `video`, `url`, `text` 중 **하나만** 채우고, 안 쓰는 변수는 `inputs`에서 빼거나 빈 값으로 둔다. 모두 비면 `EMPTY_INPUT` 에러.
- 여러 장을 넣으면 한 번에 분석해 **결과 하나**가 나온다. 장과 장 사이에 겹치는 부분(스크롤로 다시 찍힌 줄)은 Dify가 한 번만 쓴다.
- 최대 장수(10)는 임시값이다. Dify가 한 장씩 Gemini를 부르므로 무료 등급 분당 요청 한도에 따라 T05에서 조정하고 이 표를 고친다. 장수가 많을수록 분석 시간도 길어진다.
- 입력 계약 변경 이력: 2026-11-28 `file`(단일) → `images`(여러 장) + `video`. 2026-12-09 녹화 영상도 `images`로 (T29). 결과 JSON 형식은 그대로라 `schema_version`은 1.0 유지.

- 앱은 `response_mode: "streaming"`을 쓴다 (로딩 4단계 표시 + 오래 걸려도 연결이 덜 끊김).
- 일괄 분석 스크립트(C 묶음, `batch_analyze.py`)도 `streaming`을 쓴다 (`blocking`은 오래 걸리면 중간에 끊길 수 있음).
- 이 문서의 요청·응답 모양은 Dify 공개 문서 기준이다. T05에서 실제로 호출해 보고 다른 점이 있으면 이 문서를 고친다.

### 1-4. 결과 받기
- streaming: 마지막 `workflow_finished` 이벤트의 `data.outputs.result`
- blocking: 응답의 `data.outputs.result`
- `result`는 JSON **문자열**로 올 수 있다. 문자열이면 한 번 더 파싱한다.
- `workflow_finished.data.status`가 `failed`면 `INTERNAL` 에러로 처리한다.

### 1-5. 분석 멈추기 (T38)
연결을 끊어도 Dify는 워크플로우를 끝까지 돌리고 LLM 비용도 그대로 나간다. 그래서 앱이 **결과를 받기 전에 그만두면** 서버에도 멈추라고 알린다.
```
POST {DIFY_BASE_URL}/workflows/tasks/{task_id}/stop
Authorization: Bearer {DIFY_API_KEY}
Content-Type: application/json

{ "user": "<실행할 때 보낸 user와 같은 값>" }
```
- `task_id`: 스트리밍 이벤트(`workflow_started`부터 모든 이벤트)에 붙어 오는 값.
- 보내는 때: 로딩 화면을 나감(구독 취소), 전체·응답 대기 시간 초과. `workflow_finished`나 `error` 이벤트를 받았으면 이미 끝난 실행이라 보내지 않는다.
- `task_id`를 받기 전(파일 올리는 중)에 그만두면 멈출 실행이 없다.
- 응답(`{"result": "success"}`)은 기다리지 않고, 실패해도 사용자에게 알리지 않는다.
- 확인 (2026-12-10): 직접 호출하면 0.6초 만에 `workflow_finished`가 `status: stopped`로 온다. 실기기에서 뒤로 가기로 나가면 멈춘다.
- **한계**: 최근 앱 목록에서 앱을 밀어서 없애면(프로세스 종료) Dart 코드가 돌지 않아 멈추기를 보내지 못하고, Dify는 끝까지 실행한다.
  웹에서 탭을 닫아도 같다. 홈 버튼으로 앱을 내리는 것은 분석을 계속하는 게 맞다 (돌아오면 결과를 본다).
  이 경우의 비용은 Claude Console 워크스페이스 사용 한도로 막는다.

---

## 2. 로딩 4단계 (Figma `20:202`)
Dify 노드 **제목 앞에 `[1]`~`[4]`를 붙이는 것이 약속**이다. 앱은 `node_started` 이벤트의 `data.title` 앞머리만 본다. 앞머리가 없는 노드(시작, 끝 등)는 무시한다.

| 단계 | 화면 문구 | Dify 노드 (제목) |
|---|---|---|
| 1 | 이용약관을 읽고 있어요 | `[1] 입력 판별`, `[1] 원문 확보 - 이미지/영상/URL/텍스트` |
| 2 | 개인정보 수집 항목을 확인하고 있어요. | `[2] 항목 추출` |
| 3 | 제3자 제공 여부를 살펴보고 있어요. | `[3] 근거 검증`, `[3] 신호등 판정` |
| 4 | 분석 결과를 정리하고 있어요. | `[4] 요약 생성`, `[4] 결과 조립` |

- 단계 k의 노드가 시작되면: 1~(k-1)단계는 완료(체크), k단계는 진행 중.
- `workflow_finished`가 오면 4단계까지 모두 완료 → 결과 화면으로.
- 예시: `docs/mock/stream_events.txt`

---

## 3. 결과 JSON (`status: "ok"`)
전체 예시는 `docs/mock/result_ok.json`, 검증은 `docs/result.schema.json`.

| 필드 | 타입 | 화면 | 설명 |
|---|---|---|---|
| `schema_version` | `"1.0"` | | 형식 버전. 앱은 모르는 버전이면 "앱을 업데이트해 주세요" |
| `status` | `"ok"` | | |
| `analyzed_at` | `"YYYY-MM-DD"` | 요약 헤더, 근거 시트 "분석일" | 한국 날짜. 화면엔 `2026.11.27`로 표시 |
| `app_name` | string \| null | 기록, 둘러보기 | null이면 앱이 "이름 없는 앱"으로 표시하고, 결과 화면에서 사용자가 이름·종류를 넣으면 기기 기록만 고친다 (T45) |
| `category` | `sns` `shopping` `game` `study` `etc` | 요약 헤더 "쇼핑 · 날짜", 비교 탭 | 표시명: SNS/쇼핑/게임/학습/기타. `etc`면 비교 탭에 "비교할 앱이 없어요" |
| `source_type` | `image` `video` `url` `text` | | |
| `overall` | `danger` `caution` `normal` | 요약 헤더 캐릭터·"종합 위험도" | 확인 불가는 종합 등급이 될 수 없음 |
| `overall_rule_id` | string | | 디버깅용 |
| `summary` | string[3] | (앱 화면에는 안 씀, T35) | 3번째 줄은 선택 항목이 있으면 규칙 문구. 앱 종합 카드의 "꼭 알아야 할 것"은 `cards`(위험·주의 제목)·`optional_count`·`level_counts.unknown`으로 앱이 만든다 (대회 피드백 "특이사항만 부각") |
| `level_counts` | {danger, caution, normal, unknown} | "6개 항목 중 위험 2 · 주의 2 · 보통 1 · 확인 불가 1" | 보여주는 카드 기준. 0인 등급도 화면엔 표시 (디자인 기준) |
| `shown_count` | int | 위 문구의 "6개" | = `cards.length` |
| `cards[]` | 아래 표 | "항목별 신호등" 목록 + 근거 시트 | **이미 정렬됨** (위험→주의→보통→확인 불가). 앱은 순서를 바꾸지 않는다 |
| `optional_items[]` | 아래 표 | "이건 꺼도 돼요" 탭 | |
| `optional_count` | int | "선택 항목 4개는 꺼도…", "0/4개" | |
| `withdraw_guide` | string \| null | 꺼도 돼요 탭 아래 "이미 가입했나요? 동의 철회 방법" 아코디언 (문장마다 번호, Figma `269:8099`) | null이면 "동의를 취소하는 방법은 약관에서 찾을 수 없어요" |
| `metrics` | {collected_item_count, third_party_count} | 동종 앱 비교 탭 "이 앱" 막대 | 평균은 catalog(T14)에서 |
| `extracted` | object | | 추출 원본 (`prompts/schema.json`). 화면에 직접 쓰지 않음 |
| `disclaimer` | string | (디자인에 자리 없음) 결과 화면 하단 제안 | 법률 자문 아님 안내. 항상 표시 |

### `cards[]` — 항목별 신호등 행 + 근거 시트 (Figma `49:3306`, `43:2869`)
| 필드 | 화면 | 예시 |
|---|---|---|
| `field` | | `third_party` |
| `field_label` | 행의 등급 옆 회색 글씨, 시트 제목 아래 | 제3자 제공 |
| `level` | 점 색·등급 라벨, 시트 캐릭터 | `danger` |
| `rule_id` | | `R-TP-01` |
| `title` | 행의 굵은 글씨 | 연락처·위치 정보가 광고 업체 3곳에 제공돼요 |
| `reason` | 시트 "왜 '위험'인가요?" 아래, `title` 뒤에 이어서 | 광고·마케팅 목적으로 정보를 다른 회사에 제공하면 '위험'으로 분류돼요. |
| `note` | 시트 맨 아래 한 줄. null이면 숨김 | 이 항목은 선택 동의예요. 체크하지 않아도 가입할 수 있어요. |
| `evidence[]` | 시트 "약관 원문" 상자 = `evidence[0].text`, 그 아래 조항 = `evidence[0].article` | 회사는 맞춤형 광고 및 … / 제5조 ② |

- 근거 시트 "왜 'OO'인가요?" 본문 = `title` + `". "` + `reason` (디자인: "연락처·위치 정보가 광고 업체 3곳에 제공돼요. 광고·마케팅 목적으로 …")
- 조항 표시는 "개인정보 처리방침 " + `article` (null이면 조항 줄 숨김)
- `evidence[0]`은 판정 규칙에 걸린 내용이 담긴 문장이다 (판정 코드가 정렬, `prompts/rules.md` 3-1절). 추출 근거에 맞는 문장이 없으면 보장하지 못한다
- `level: unknown`이면 `evidence`가 빈 배열. 시트는 열리고, 원문 상자 자리에 점선 상자 "관련 문장을 찾지 못했어요"와 "직접 확인하는 방법"(앱 고정 문구)을 보여준다. 관련 법은 숨긴다 (T43, Figma `281:14851`)
- 시트의 **관련 법** 상자(법 이름·조문·쉬운 설명)는 결과 JSON에 없다. 앱이 `rule_id`(없으면 `field`)로 `prompts/rules.md` 8절 표에서 찾는다 (`app/lib/api/legal_basis.dart`).

### `optional_items[]` — 이건 꺼도 돼요 행 (Figma `53:4493`)
| 필드 | 화면 | 예시 |
|---|---|---|
| `id` | 토글 상태 키 (저장 안 함) | `c4` |
| `label` | | 마케팅 정보 수신 동의 (원문 그대로) |
| `level` | 점 색·등급 라벨, 옆에 항상 "선택" | `caution` |
| `related_fields` | | `["ads_marketing"]` |
| `title` | 굵은 제목 | 마케팅 정보 수신 |
| `desc` | 설명 | 할인·이벤트 소식을 문자나 알림으로 받아요. |

### 동종 앱 비교 탭 (Figma 최종 `269:5967`)
이 탭은 결과 JSON 하나로 그릴 수 없다. **결과의 `category`·`metrics`** + **catalog의 카테고리 평균**(`data/catalog.json`의 `category_avg`, T14)을 앱에서 합쳐 그린다. 배지·한 줄 요약 문구를 고르는 규칙은 T13이 `docs/compare-rules.md`에 정하고, 앱(T23)은 그 규칙을 그대로 구현한다.

| 화면 요소 (디자인 예시) | 값이 오는 곳 |
|---|---|
| 상단 카드 아이콘 (쇼핑백) | `category` → 카테고리 아이콘 |
| "**쇼핑** 앱 6개와 비교했어요" | `category` 표시명 + `category_avg[category].app_count` |
| "미리 분석한 앱의 평균 · 2026.11 기준" | 고정 문구 + catalog의 `updated_at` (연·월) |
| "이 앱은 쇼핑 앱 평균보다 정보를 주는 회사가 많아요." | `category` 표시명 + 두 지표 중 하나를 골라 만든 문장 → **T13 규칙** |
| "다른 **쇼핑** 앱과 비교해 보기 >" | `category` 표시명. 누르면 둘러보기(T25)를 이 카테고리 필터로 연다 |
| 카드 1 제목 "수집 항목 수" | 고정 문구 (지표 `collected_item_count`) |
| 카드 1 "이 앱 18개" | `metrics.collected_item_count` + "개" |
| 카드 1 "평균 9개" | `category_avg[category].collected_item_count` + "개" |
| 카드 1 배지 "▲ 평균보다 많아요" | 이 앱 값 ÷ 평균 → **T13 규칙** |
| 카드 2 제목 "제 3자 제공 업체 수" | 고정 문구 (지표 `third_party_count`) |
| 카드 2 "이 앱 3곳" | `metrics.third_party_count` + "곳" |
| 카드 2 "평균 1.2곳" | `category_avg[category].third_party_count` + "곳" |
| 카드 2 배지 "▲ 평균보다 많아요" | 이 앱 값과 평균 비교 → **T13 규칙** |
| 막대 길이 | 두 값 중 큰 쪽을 막대 전체 길이로 두고 비례 (디자인: 이 앱 18 = 전체, 평균 9 = 절반) |

`metrics` 계산 방법은 `prompts/rules.md` 7절. 디자인 예시 값은 `docs/mock/result_ok.json`(이 앱 18개·3곳)과 T14 catalog 예시(쇼핑 평균 9.0·1.2)에 해당한다.

- 배지는 많아요(▲ 빨강)·적어요(▼ 파랑)·비슷해요(= 회색) 세 가지다. "평균의 N배"는 쓰지 않는다 (`docs/compare-rules.md` 4절).
- 평균값 표시는 소수 첫째 자리이고, `.0`이면 정수로 보인다 (9.0 → "9개", 1.2 → "1.2곳").

**비교할 수 없을 때**
- `category`가 `etc`이거나, catalog에 그 카테고리 평균이 없으면 → "아직 비교할 '기타' 앱이 없어요" + 다른 종류 고르기
- 결과가 확인 불가 위주라 `collected_items`를 찾지 못했어도 `metrics`는 0으로 온다. 0을 평균과 비교하면 "적어요"로 오해할 수 있으니, 해당 필드 카드가 `unknown`이면 그 지표 카드는 막대 없이 "비교 안함"으로 보여준다.

---

## 4. 에러 JSON (`status: "error"`)
```json
{ "schema_version": "1.0", "status": "error", "error": { "code": "NOT_A_POLICY", "message": "…" } }
```
`message`는 그대로 화면에 보여줄 수 있는 문장이다. 앱은 `code`에 맞춰 해결 방법과 버튼을 덧붙인다 (`app/lib/screens/analysis/failure_guide.dart`, T44). `UNREADABLE`만은 최종 디자인 안내("확대하지 말고 원래 크기로")와 어긋나서 `message` 대신 앱에 있는 문구를 쓴다.

| code | 언제 | message 예 |
|---|---|---|
| `EMPTY_INPUT` | images·video·url·text가 모두 비어 있음 | 분석할 약관을 넣어 주세요. |
| `NOT_A_POLICY` | 약관·동의 화면이 아님 | 약관이나 동의 화면을 찾지 못했어요. 가입 동의 화면이 보이게 다시 캡처해 주세요. |
| `INSUFFICIENT_POLICY` | 보여줄 카드가 모두 확인 불가 | 약관 내용이 너무 짧아서 판단하기 어려워요. 처리방침 전체 링크를 넣어 주세요. |
| `FETCH_FAILED` | URL을 열 수 없음 | 링크를 열 수 없어요. 처리방침 내용을 복사해서 텍스트로 넣어 주세요. |
| `UNREADABLE` | 이미지·영상의 글자를 읽을 수 없음 | 글자가 잘 보이지 않아요. 화면을 확대해서 다시 캡처해 주세요. |
| `TOO_LONG` | 입력이 처리 한도를 넘음 | 약관이 너무 길어요. 개인정보 처리방침 부분만 넣어 주세요. |
| `INTERNAL` | 그 밖의 실패, Dify 실행 실패 | 잠시 문제가 생겼어요. 조금 뒤에 다시 시도해 주세요. |

네트워크 끊김·타임아웃·HTTP 에러는 Dify까지 가지 못한 경우라 앱이 직접 `INTERNAL`과 같은 화면을 보여준다.

---

## 5. 앱이 기기에 저장하는 것 (기록 화면, G 묶음 참고)
`app_name`, `category`, `overall`, 분석한 시각, 그리고 기록을 눌러 결과를 다시 보기 위한 결과 JSON (`extracted.fields.*.evidence`는 비움). **캡처 이미지·영상·URL·붙여넣은 원문은 저장하지 않는다.** T24에서 확정 (`docs/design-map.md` "기록에 저장하는 것", 코드 `app/lib/data/analysis_history.dart`).

## 6. 바꿀 때
- 필드를 추가·변경하면 `schema_version`을 올리고, `docs/result.schema.json`, `data/scripts/build_mocks.py`를 고쳐 목업을 다시 만든다.
- 함께 고칠 곳은 `docs/bundles.md`의 "묶음 사이에 같이 고쳐야 하는 연결" 표.

## 7. 사전 분석 catalog (`data/catalog.json`, T14)
둘러보기(Figma `43:486`)의 앱 목록과 비교 탭(`56:1398`)의 카테고리 평균. 형식 `docs/catalog.schema.json`, 목업 `docs/mock/catalog.json`.
```json
{
  "schema_version": "1.0",
  "updated_at": "2026-12-05",
  "category_avg": {
    "shopping": { "app_count": 6, "collected_item_count": 9.0, "third_party_count": 1.2 },
    "sns": { … }, "game": { … }, "study": { … }
  },
  "apps": [
    { "app_id": "oomarket", "app_name": "OO마켓", "category": "shopping", "overall": "caution",
      "analyzed_at": "2026-11-27", "icon": null, "policy_url": "https://…",
      "result": { "...": "3절 결과 형식 그대로" } }
  ]
}
```
| 필드 | 화면 | 설명 |
|---|---|---|
| `updated_at` | (선택) 둘러보기 "○월 ○일 기준" | catalog를 만든 날 |
| `category_avg.<카테고리>` | 비교 탭 "평균 9개" | `sns` `shopping` `game` `study` 네 개 항상 있음. 계산 규칙 `docs/compare-rules.md` 1절 |
| `…app_count` | | 평균에 들어간 앱 수. **3개 미만이면 비교 탭은 "비교할 앱이 없어요"** |
| `…collected_item_count`, `…third_party_count` | | 소수 첫째 자리. 평균 낼 앱이 없으면 `null` |
| `apps[]` | 둘러보기 목록 | `apps.csv` 순서. 카테고리 칩(전체/SNS/쇼핑/게임/학습)은 `category`로 거른다 |
| `apps[].icon` | 목록 아이콘 | `null`이면 카테고리 아이콘 |
| `apps[].result` | 누르면 결과 화면 | 3절 결과 그대로 → **분석 없이 결과 화면을 바로 연다**. `app_name`·`category`는 이 행 값과 같다 |

- `apps[].category`에는 `etc`(기타)도 들어간다 (둘러보기 "기타" 칩, 링크 재사용 시트). `category_avg`는 4개 카테고리만 있어서 기타 앱의 비교 탭은 "비교할 앱이 없어요" (T50).

**배포 방식: 앱 assets에 넣어 빌드 (2026-11-29 결정)**
- `python data/scripts/export_catalog.py --copy-to app/assets/catalog.json`으로 만든 파일을 앱이 `assets/catalog.json`으로 읽는다 (`pubspec.yaml`의 assets에 등록, T25).
- 이유: 가장 단순하고 오프라인에서도 된다. 30여 개 결과라 수백 KB. 사전 분석은 대회 기간에 몇 번만 갱신하므로 다시 빌드해도 된다.
- 원격 URL(시트 "웹에 게시" 등)은 인증·캐시·실패 처리가 늘어나서 쓰지 않는다. 갱신이 잦아지면 다시 검토.
