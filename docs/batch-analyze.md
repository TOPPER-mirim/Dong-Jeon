# 일괄 분석 (T12)

앱 30여 개를 `data/scripts/batch_analyze.py`로 일괄 분석한다.
기획서에는 "구글 시트 + Zapier로 일괄 분석"이라고 적혀 있었지만 **Zapier는 쓰지 않기로 했다** (2026-11-29 검토, 2026-11-30 확정). 발표에서 기획서와 다른 점으로 설명한다.

## Zapier를 쓰지 않는 이유
| 필요한 것 | Zapier 무료 플랜 (2026-11-29·30 확인) |
|---|---|
| Dify API 호출 | Dify를 부르는 **Webhooks by Zapier가 유료 전용(Premium) 앱** |
| 시트 행 트리거 → Dify 호출 → 결과 파싱 → `results` 행 추가 → `apps` 상태 갱신 (최소 4단계) | **2단계 Zap만** (트리거 1 + 동작 1). 여러 단계는 유료(Professional, 월 $19.99부터) |
| 앱 30여 개 × 단계 수만큼 실행 | 월 100 task |
| 원문을 한국에서 가져오기 (해외 접속 시 영어판·차단 문제, T06 CapCut) | Zapier 서버는 해외 |

출처: [Zapier 요금제](https://zapier.com/pricing), [Zapier 도움말: 무료 플랜](https://help.zapier.com/hc/en-us/articles/32337438839565),
[Webhooks by Zapier](https://zapier.com/apps/webhook), [커뮤니티: 무료 플랜의 웹훅](https://community.zapier.com/code-webhooks-52/are-webhooks-available-in-the-free-version-31842)

검토했지만 고르지 않은 것: 14일 체험판(기간이 끝나면 멈춤), 유료 Professional(월 $19.99부터).

스크립트로 하면 좋은 점
- 처리방침 페이지를 **이 컴퓨터(한국)에서 열어** 글자만 Dify에 보낸다 → 영어판이 오는 문제가 없다. 글자 뽑는 코드는 Dify 노드와 같다 (`n1_url_clean.py`).
- 결과 JSON 전체를 레포(`data/results/`)에 남겨 정확도 평가(D 묶음)와 catalog(T14)에 그대로 쓴다.
- 비용 없음. 키는 환경 변수로만 쓴다.

## 흐름
```
구글 시트 apps 탭 ──(CSV 내려받기)──▶ data/apps.csv
                                         │ python data/scripts/check_apps.py      URL·본문 확인
                                         │ python data/scripts/batch_analyze.py   Dify 일괄 분석
                                         ▼
                     data/results/<app_id>.json  +  data/results.csv ──(가져오기)──▶ 시트 results 탭
                                         │ python data/scripts/export_catalog.py  (T14)
                                         ▼
                                   data/catalog.json ──▶ 앱 assets
```

## 실행
1. Dify 워크플로우 앱 → **API 접근** → API 키 만들기. 키는 레포·채팅·문서에 붙여 넣지 않는다.
2. 환경 변수로 넣고 실행 (레포 루트에서):
   ```powershell
   $env:DIFY_API_KEY = "app-..."          # 이 창에서만 유효
   python data/scripts/check_apps.py      # 먼저 URL 확인
   python data/scripts/batch_analyze.py --dry-run
   python data/scripts/batch_analyze.py --limit 5     # 이슈 완료 조건 1: 앱 5개
   python data/scripts/batch_analyze.py               # 나머지 전부
   python data/scripts/batch_analyze.py --retry-failed
   ```
3. `data/results.csv`를 시트 `results` 탭에 가져오기(현재 시트 바꾸기), `data/apps.csv`도 `apps` 탭에 다시 가져오기(상태 반영).
4. `python data/scripts/export_catalog.py` → `data/catalog.json` 커밋.

## 앱마다 원문을 어디서 가져오나 (`apps.csv`의 `fetch`)
| 값 | 동작 | 쓰는 경우 |
|---|---|---|
| `local` | 이 컴퓨터에서 페이지를 열어 글자를 `text`로 보냄. 이 컴퓨터에서 막힌 주소(127.0.0.1)면 자동으로 `url`로 보냄 | 기본 |
| `dify` | `url`을 보내 Dify가 엶 | 이 컴퓨터에서 안 열리는 사이트 (게임 사이트가 막힌 PC) |
| `file` | `data/policies/<app_id>.txt`를 `text`로 보냄 | 자바스크립트로 그리는 페이지 (인스타그램, 틱톡, 밴드, 듀오링고). 브라우저에서 본문을 복사해 붙여 넣기 |

## 주의: 요약 페이지
카카오처럼 처리방침 URL이 **요약 페이지**("자세한 내용은 아래 처리방침을 참고해주세요")이고 전체 본문은 자바스크립트로 불러오는 곳이 있다. 결과에서 위탁·제3자 목록이 비어 있으면 원문이 요약인지 의심하고, 전체 본문을 `data/policies/<app_id>.txt`로 넣는다.

## 처음 실행에서 알게 된 것 (2026-11-30)
- Dify가 `partial-succeeded`를 줄 때가 있다: '기본값' 오류 처리 노드(요약 LLM "Unknown error", URL 가져오기)가 실패해도 결과는 계약 형식으로 나온 경우. 스크립트는 결과를 저장하고 `ℹ️`로 실패 노드를 보여 준다. 요약 LLM이 실패한 앱(틱톡·배틀그라운드·엠베스트)은 문장이 모두 기본 문장이라 `--only`로 다시 돌리면 LLM 문장으로 바뀐다.
- 학교 와이파이가 게임 사이트를 막는다 → 게임 앱은 VPN을 켜고 돌린다.

## 분석 결과 재사용 (T37)

일괄 분석한 결과(`data/catalog.json` → 앱 `assets/catalog.json`)는 둘러보기뿐 아니라 **홈 분석에도 다시 써요.**
한 번 분석한 처리방침은 Dify(Gemini)를 다시 부르지 않아 비용과 기다리는 시간이 들지 않아요.

- 일치 기준 (`app/lib/data/analyzed_lookup.dart`)
  - 링크: catalog `policy_url`과 같은 주소. `http`/`https`, `www.`, 대소문자, 끝의 `/`, `#` 뒤,
    언어·추적용 `?` 값(`hl`, `lang`, `locale`, `utm_*` 등)은 무시하고, 문서를 가르는 `?` 값(알라딘 `pType=3`)은 비교해요.
  - 앱 이름: 입력에 앱 이름이 있을 때만 (띄어쓰기·대소문자 무시). 지금 홈 입력에는 이름이 없어 링크로만 찾아요.
    캡처·녹화는 앱 이름을 Dify가 읽어 내야 알 수 있어서 재사용하지 않아요.
- 일치하면 "이미 분석한 앱이에요 (분석일 …)" 시트에서 고르게 해요.
  - **저장된 결과 보기**: 로딩 없이 결과 화면을 열고, 새로 분석했을 때처럼 기록에 남겨요. 결과의 분석 날짜는 일괄 분석한 날이에요.
  - **새로 분석하기**: 처리방침이 바뀌었을 수 있으니 평소처럼 Dify로 분석해요.
- `policy_url`이 없는 앱(`fetch=file`로 본문을 붙여 넣은 무신사 등)은 링크로 찾을 수 없어요.

## 실패 처리
- 실패하면 `apps.csv`의 `status`가 `실패`, `note`에 이유 (예: `NOT_A_POLICY: Dify가 URL을 직접 엶`, `HTTP 429 …`).
- 에러 결과(`status: error`)도 `data/results/<app_id>.json`에 저장되고 catalog에는 들어가지 않는다.
- 429·5xx·연결 끊김은 30초·10초 간격으로 2번 더 시도한다. 앱 사이에는 5초 쉰다 (`--sleep`).
- `TOO_LONG` (6만 자 초과, 예: 마이크로소프트 통합 처리방침): 해당 서비스 부분만 `data/policies/<app_id>.txt`로 잘라 `fetch: file`.

## 완료 확인 (T12)
| # | 확인 | 결과 |
|---|---|---|
| 1 | 앱 5개 자동 처리 (`--limit 5`) | ✅ 2026-11-29 카카오톡·유튜브·X·스냅챗·디스코드 모두 정상 결과. 카카오 URL이 요약 페이지였음 → 본문 붙여 넣기로 바꿈, 판정 규칙 R-OS-02 추가 |
| 2 | 30여 개 전체 완료, 실패한 앱은 이유 기록 | ✅ 2026-11-30 정상 결과 30개 (SNS 10·쇼핑 6·게임 5·학습 9). 실패·보류: 크림(이 PC·Dify 모두 FETCH_FAILED), 메이플스토리·쿠키런(자바스크립트 페이지), 로블록스(403) → 본문 붙여 넣기 대기 |
