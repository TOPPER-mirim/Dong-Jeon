# 동전 앱 (Flutter)

Android가 우선이고, 같은 코드를 웹으로도 빌드해요 (T31).
작업 전에 루트의 [CLAUDE.md](../CLAUDE.md)와 [docs/design-map.md](../docs/design-map.md)를 먼저 읽어 주세요.

- 확인한 환경: Flutter 3.41.4 (stable), Dart 3.11.1
- Android 패키지 이름: `com.topper.dongjeon`

## 실행

`app/` 폴더에서 실행해요.

```bash
flutter pub get
flutter run --dart-define=USE_MOCK=true            # 연결된 기기·에뮬레이터
flutter run -d chrome --dart-define=USE_MOCK=true  # 웹
flutter analyze
flutter test
```

- `USE_MOCK=true`: 실제 Dify 호출 없이 `assets/mock/`의 목업을 써요. 결과는 `--dart-define=MOCK_RESULT=ok`(기본)`|unknown|error`로 골라요. 홈에서 파일·링크·텍스트로 분석을 시작하면 목업 결과까지 볼 수 있어요.
- API 키와 엔드포인트는 코드에 적지 않고 `--dart-define`으로만 넣어요 (아래 "분석 서비스").
- 디버그 빌드의 홈에는 **공통 위젯 미리보기** 버튼이 있어요. 릴리스 빌드에는 `--dart-define=SHOW_PREVIEW=true`를 넣었을 때만 나와요.

## 분석 서비스

모든 분석 호출(홈 입력, 플로팅 캡처·녹화)은 `lib/api/analysis_service.dart` 하나로 해요. 형식은 [docs/api.md](../docs/api.md)가 기준이에요.

```dart
final service = AnalysisService.fromConfig(); // 설정에 따라 목업 또는 Dify
service.analyze(UrlInput(url)).listen((event) {
  switch (event) {
    case AnalysisProgress(:final stage):   // 로딩 단계 (stage.number, stage.message)
    case AnalysisCompleted(:final result): // AnalysisResult
    case AnalysisFailed(:final error):     // error.message를 그대로 보여줘요
  }
});
```

- 입력: `ImagesInput`(캡처 1~10장, 화면 위→아래 순서), `VideoInput`, `UrlInput`, `PastedTextInput`. 파일은 `UploadFile`(바이트 + 파일 이름)로 넣어요.
- 실패도 `AnalysisFailed` 이벤트로 와요. `error.code`는 api.md의 에러 코드, `error.kind`는 실패한 곳(네트워크·타임아웃·서버 등)이에요.
- 구독을 끊으면(`cancel`) 진행 중인 요청도 끊어요.

실제 Dify를 부르려면 `app/dart_defines.json`을 만들어요. 이 파일은 `.gitignore`에 있어서 커밋되지 않아요.

```json
{ "DIFY_BASE_URL": "https://api.dify.ai/v1", "DIFY_API_KEY": "(워크플로우 앱의 API 키)" }
```

```bash
flutter run --dart-define-from-file=dart_defines.json
```

- `--dart-define` 값은 빌드 결과물 안에 들어가요. 특히 **웹 빌드는 누구나 키를 볼 수 있으니** 배포 방식은 T31에서 확인해요.
- 실제 Dify 호출은 아직 확인하지 못했어요 (T09 이후). 웹에서의 호출(CORS)도 그때 확인해요.

## 폴더 구조

```
lib/
  main.dart, app.dart   앱 시작, 이름 있는 경로(AppRoutes), 스플래시 → 메인 전환
  config.dart           --dart-define 설정
  api/                  분석 서비스, 결과 모델 (T18)
  theme/                색, 간격·모서리, 글자 스타일, 신호등 등급(RiskLevel)
  widgets/              공통 위젯
  screens/              화면 (main_shell: GNB + 탭 3개, home/: 홈 구역, analysis/: 로딩·임시 결과, dev/: 개발용)
  data/                 목업 읽기
assets/
  icons/ characters/ splash/ home/ loading/   Figma에서 내보낸 이미지
  fonts/                       글꼴과 라이선스
  mock/                        docs/mock/ 복사본
test/
```

`docs/mock/`이 바뀌면 `assets/mock/`에도 복사해요. 두 폴더가 다르면 `flutter test`가 실패해요.

## 공통 위젯

화면 이슈(T19~T25)는 아래 위젯을 가져다 조립해요.
색·간격·글자는 `theme/`의 토큰을 쓰고, 등급의 색·라벨·캐릭터는 `RiskLevel`에서만 가져와요.

| 위젯 | 파일 | Figma | 쓰는 곳 |
|---|---|---|---|
| `AppGnb` | app_gnb.dart | `14:1877` | 탭 이동 |
| `DongjeonCharacter` | dongjeon_character.dart | `14:269` | 결과, 시트, 로딩 |
| `AppFilterChip` | app_filter_chip.dart | `28:566` | 기록, 둘러보기 |
| `AppFilterButton` | app_filter_button.dart | `43:1829` | 기록 (필터가 적용되면 `selected: true`) |
| `AppSegmentedTabs` | app_segmented_tabs.dart | `53:4152` | 결과 탭 |
| `AppToggle` | app_toggle.dart | `47:1405` | 이건 꺼도 돼요 |
| `AppPrimaryButton` | app_primary_button.dart | `43:3133` | 시트, 폼 |
| `showAppBottomSheet` | app_bottom_sheet.dart | `43:2871` | 근거 상세, 필터 |
| `AppSearchField` | app_search_field.dart | `30:838` | 둘러보기 |
| `AppListRow` | app_list_row.dart | `30:763`, `43:704` | 둘러보기, 기록(`showArrow: true`) |
| `SignalRow` | signal_row.dart | `53:4257` | 결과 요약 |
| `LevelDot`, `ArrowRightIcon` | level_dot.dart, app_icons.dart | - | 위 위젯 내부 |

홈의 입력 탭(`37:356`)과 아코디언(`47:1527`)은 홈에서만 써서 `screens/home/`에 있어요.
로딩 단계(`21:316`)는 로딩에서만 써서 `screens/analysis/`에 있어요. 끄기 항목 행(`53:4857`), 플로팅 버튼은 아직 없어요. 각 화면 이슈에서 만들어요.

## 홈 (T19)

- 10가지 항목과 신호등 문구는 `screens/home/home_texts.dart`에 있어요. 원본은 `prompts/fields.md`이고, 다르면 `flutter test`가 실패해요.
- 고른 캡처·영상은 메모리에만 들고 있어요. Android에서 선택 도구가 앱 캐시에 만든 사본은 읽은 뒤 지워요.
- 갤러리에서 실제로 고르는 동작과 사본 삭제는 Android 기기에서 아직 확인하지 못했어요.

## 분석 로딩 (T20)

- 어디서 시작하든 `AnalysisScreen(input: ..., service: ...)`를 열면 돼요 (홈, 플로팅 T30).
- 단계 k가 진행 중이면 1~(k-1)단계에 체크가 켜져요. 체크가 켜질 때는 상자 색·아이콘·글자 색이 0.5초 동안 서서히 바뀌어요(Figma에는 움직임이 없어요). 결과가 오면 4개가 모두 켜지고 1.1초 뒤 결과 화면으로 바뀌어요.
- 기록 저장은 `data/analysis_history.dart`의 `saveAnalysisRecord`를 불러요. **지금은 아무것도 저장하지 않아요** (T24에서 구현).

## 분석 결과 (T21)

- `screens/analysis/result_screen.dart`는 상단 바·탭 3개·하단 안내, `summary_tab.dart`는 요약 탭, `evidence_sheet.dart`는 근거 상세 시트예요.
- `can_off_tab.dart`는 "이건 꺼도 돼요"(T22), `compare_tab.dart`는 "동종 앱 비교"(T23) 탭이에요. 탭을 바꾸면 스크롤 위치는 처음으로 돌아가요.
- 비교 문구 규칙은 `data/compare.dart`에 있어요. 기준은 `docs/compare-rules.md`예요.
- 카테고리 평균은 `assets/catalog.json`에서 읽어요(목업 모드는 `assets/mock/catalog.json`). `data/catalog.json`이 바뀌면 레포 루트에서 `python data/scripts/export_catalog.py --copy-to app/assets/catalog.json`으로 다시 만들거나 그 파일을 복사해요. 두 파일이 다르면 `flutter test`가 실패해요.
- 항목 카드는 결과에 온 순서 그대로 보여줘요. 확인 불가 행은 눌러도 시트가 열리지 않아요.
- 근거 시트의 원문과 조항은 첫 번째 근거(`evidence[0]`)예요.

## 플로팅 버튼 (T26)

- **구현 방식 결정: 네이티브(Kotlin 포그라운드 서비스 + `WindowManager`)**, Flutter 오버레이 패키지(`flutter_overlay_window`)는 쓰지 않아요.
  - 이 버튼은 창을 여러 개 오가야 해요. 끄는 동안에만 화면 전체에 삭제 영역을 띄우고, 메뉴를 펼치면 화면 전체를 어둡게 해요. 패키지는 창 하나의 크기·위치만 바꿀 수 있어서 이 동작이 어색해요.
  - 캡처·녹화(T27, T28)의 MediaProjection도 네이티브여야 해서, 같은 서비스에 붙여요.
- 파일
  - `android/.../floating/FloatingService.kt`: 버튼·메뉴·삭제 창, 가장자리 붙기, 4초 뒤 흐려지기, 알림
  - `android/.../floating/FloatButtonView.kt`: 버튼 하나 그리기
  - `res/drawable/ic_float_*.xml`: 아이콘 (Figma SVG 경로 그대로)
  - Dart: `lib/floating/floating_button.dart`(채널 `dongjeon/floating`), 홈의 켜기·끄기 카드 `screens/home/floating_card.dart`
- Figma PNG 내보내기에는 캔버스 회색 배경이 같이 찍혀서, 원·그라데이션·빛 번짐은 코드로 그리고 아이콘만 벡터로 써요.
- **창 세 개**
  - 버튼 창: 끌어서 옮기고, 놓으면 가까운 가장자리에 붙어요.
  - 삭제 창: 끄는 동안만 떠요. 터치는 통과해요.
  - 메뉴 창: 메뉴 밖이나 뒤로 가기를 누르면 접혀요.
  - 끄는 동안 진짜 버튼 창은 투명하게 두고, 삭제 창 위의 "그림자 버튼"이 손가락을 따라가요. 버튼 창을 다시 붙여 맨 위로 올리면 터치가 취소되고, 삭제 창을 늘 띄워 두면 Android 12+에서 다른 앱 터치가 막히기 때문이에요.
- **권한**
  - "다른 앱 위에 표시"(`SYSTEM_ALERT_WINDOW`): 홈 카드의 토글을 켜면 안내 시트 → 설정 → 돌아오면 바로 켜져요.
  - 알림(Android 13+): 처음 켤 때 한 번 물어봐요. 거절해도 버튼은 떠요(끄기 알림만 안 보여요).
  - 포그라운드 서비스 타입은 `specialUse`예요. T27에서 `mediaProjection`을 더해요.
- 메뉴: 녹화는 아직 "곧 추가돼요" 안내만 떠요(T28). 정보 → 앱의 사용 안내 시트, 더보기 → 앱 열기(가정, `docs/design-map.md`).

## 화면 캡처 (T27)

- 파일: `floating/ScreenProjection.kt`(MediaProjection 세션), `floating/ProjectionConsentActivity.kt`(동의 팝업만 띄우는 투명 화면)
- 흐름: 캡처 버튼 → 세션이 없으면 동의 팝업 → 포그라운드 서비스 타입에 `mediaProjection`을 더한 **뒤** 세션 만들기(Android 14+ 순서 규칙) → 버튼 숨김 → 찍기 → 버튼 다시 표시
- **동의는 버튼을 켜 둔 동안 한 번만 물어요.**
  - Android 14+는 동의 한 번에 VirtualDisplay를 한 번만 만들 수 있어요. 그래서 동의를 받으면 VirtualDisplay를 켜 두고, 캡처할 때마다 최근 화면을 꺼내요.
  - 버튼을 끄거나, 상태 표시줄에서 공유를 멈추거나, 화면이 잠기면 세션이 끝나요. 다음 캡처 때 다시 물어요.
  - 세션이 켜져 있는 동안은 시스템이 화면 공유 표시(상태 표시줄 칩)를 보여 줘요.
  - 녹화(T28)도 이 세션을 같이 쓸 예정이에요.
- **버튼이 찍히지 않게:** 버튼 창을 투명하게 하고, 그 뒤에 그려진 화면이 올 때까지 기다려요. 화면이 바뀌지 않으면 0.7초 뒤 최근 화면을 써요.
- **임시 파일:** 앱 캐시 `floating_capture/`에 PNG 한 장만 둬요.
  - 새로 찍을 때와 버튼을 끌 때 비워요.
  - 분석이 끝난 뒤 지우는 것은 T30에서 해요.
  - 갤러리에는 저장하지 않아요.

## 화면 녹화 (T28)

- **흐름:** 메뉴의 녹화 → (세션이 없으면 동의) → 녹화 시작
  - 녹화하는 동안 메인 버튼이 작고 흐린 모양에 경과 시간을 보여 줘요(`14:1408`).
  - 메뉴를 열면 녹화 버튼 자리에 빨간 정지 버튼이 나와요(`43:349`). 누르면 멈춰요.
- **캡처와 세션을 같이 써요.** Android 14+는 VirtualDisplay를 새로 만들 수 없어서, 녹화하는 동안만 같은 VirtualDisplay의 출력을 `MediaRecorder`로 돌렸다가 끝나면 캡처용으로 되돌려요. 녹화 중에는 캡처할 수 없어요(안내가 떠요).
- **설정**
  - 소리 없이 H.264/MP4, 짧은 변 720px, 15fps, 1.5Mbps
  - 최대 60초(넘으면 자동으로 멈춤), 1초보다 짧으면 버려요.
  - 예상 크기는 60초에 약 11MB예요. **실기기에서 실제 크기와 업로드 시간을 재서 여기에 적고**, T29에서 Dify 업로드 한도와 같이 조정해요.
- **임시 파일:** 캡처와 같은 `floating_capture/` 폴더에 MP4 한 장만 둬요.
  - 녹화 중에 버튼을 끄면(드래그 삭제, 알림 끄기) 녹화도 버려요.
  - 상태 표시줄에서 공유를 멈추면 거기까지 녹화한 것으로 끝내요.
- **녹화에 플로팅 버튼도 찍혀요.** 녹화 중에는 작고 흐린 모양이라 약관 글자를 많이 가리지 않아요. 다른 앱 창만 빼고 녹화하는 방법은 없어요.
- 지금은 멈추면 "녹화했어요 (n초, xMB)" 안내만 떠요. 분석으로 넘기는 건 T29(영상 분석) 뒤에 T30 흐름에 붙여요.

## 캡처 → 분석 → 결과 (T30)

- **흐름**
  1. 캡처를 저장하면 서비스가 앱을 앞으로 가져와요. `EXTRA_LAUNCH_ACTION = capture` + 파일 경로를 같이 넘겨요.
  2. `MainShell`이 캡처 확인 화면(`floating/capture_preview_screen.dart`)을 열어요.
  3. "이대로 검사하기" → 분석 로딩(T20) → 결과(T21) → 기록 저장(T24). 기록 저장은 `AnalysisScreen`이 해요.
- **임시 파일**
  - Dart가 `readCapture`로 파일을 읽는 즉시 네이티브가 지워요. 이후로는 메모리에만 있어요.
  - 캡처 폴더 밖의 경로는 읽지 않아요.
- **가입하던 앱으로 돌아가기**
  - 결과(또는 로딩 에러)를 닫고 메인으로 돌아오면 `moveTaskToBack`으로 앱을 뒤로 보내요. 그러면 가입하던 앱이 다시 보이고, 플로팅 버튼은 그대로 떠 있어요.
  - 이걸 알아채려고 `MainShell`이 `appRouteObserver`의 `didPopNext`를 써요. `AnalysisScreen`이 결과로 `pushReplacement`해서, 화면을 `await`해서는 알 수 없기 때문이에요.
  - 결과에서 "다른 앱과 비교해 보기"로 둘러보기를 열면 앱에 머물러요.
  - "다시 찍기"를 누르면 바로 가입하던 앱으로 돌아가고, 확인 화면에서 뒤로 가면 앱에 머물러요.
- **남은 것**
  - 캡처 자르기는 하지 않았어요(선택 항목).
  - 녹화 입력도 같은 흐름에 붙여요 (T28, T29 뒤).
- **테스트 기기:** _실기기 확인 후 기종·Android 버전을 적어 주세요_ (minSdk 24, targetSdk 36)

## 디자인과 다른 점·남은 것

- **탭 위치:** 이슈 제목은 "하단 탭"이지만 Figma의 GNB는 화면 위에 있어서 Figma를 따랐어요.
- **터치 영역:** GNB 아이콘의 터치 영역을 48로 넓혔어요. 아이콘 위치와 간격은 디자인과 같아요.
- **앱 아이콘:** 런처 아이콘과 웹 파비콘은 Flutter 기본값이에요.
- **홈의 링크·텍스트 탭, 파일을 고른 상태:** 디자인에 없어서 파일 첨부 영역과 같은 높이로 만들었어요.
- **개인정보 가리기 안내:** 디자인에 없어서 입력 카드 안, 입력 영역 바로 아래에 넣었어요 (파일 첨부·텍스트 탭).
- **입력 탭 글꼴:** Figma는 Noto Sans KR이지만 앱 글꼴인 Pretendard를 썼어요.
- **법률 자문 안내:** 결과 화면 디자인에 자리가 없어서 모든 탭의 아래에 고정했어요.
- **원문 강조:** Figma 시트는 원문의 일부를 등급 색으로 강조하지만, 결과 JSON에 강조할 범위가 없어서 강조하지 않아요.
- **시트 버튼:** Figma처럼 보통은 "분석 결과 자세히 보러가기"(시트 닫기), 주의·위험은 "꺼도 되는 항목 확인하기"(꺼도 돼요 탭으로 이동)예요. 꺼도 되는 항목이 하나도 없으면 "확인"으로 바꿔요.
- **아코디언 문구:** Figma의 펼침 예시 대신 `prompts/fields.md`의 문구를 써요.

## 글꼴

`assets/fonts/`에 있고 pubspec.yaml에 등록했어요. 코드에서는 `AppText.of`(본문)와 `AppText.title`(등급 이름)을 써요.

| 글꼴 | 버전·굵기 | 라이선스 |
|---|---|---|
| Pretendard | 1.3.9, 400·500·600·700 (OTF) | SIL OFL 1.1 (`LICENSE-Pretendard.txt`) |
| Jalnan Gothic (여기어때 잘난체 고딕) | 한 가지 (OTF) | 무료, 수정·재배포 가능 (`LICENSE-JalnanGothic.txt`) |

## 이미지 에셋을 다시 만들 때

`flutter_svg`는 SVG의 흐림·그림자 필터를 그리지 못해서 `characters/*.png`와 `splash/face.png`는 PNG(3배)로 넣었어요.
Figma의 PNG 내보내기에는 캔버스 배경색이 함께 찍혀서 이렇게 만들었어요.

1. Figma에서 해당 노드를 SVG로 내보내요 (`14:2`, `14:19`, `14:43`, `102:2566`, `49:3287`).
2. 노드 바깥의 배경 도형(캔버스·섹션·프레임 배경)만 지워요.
3. Chrome의 canvas에 3배 크기로 그려 투명 PNG로 저장해요.

로딩 캐릭터(`loading/face.png`)는 `20:202`의 `Group 14`(바깥 빛 포함 314×314)를 같은 방법으로 만들었어요. Chrome에서는 빛 필터의 `feComposite operator="out"` 때문에 캐릭터 둘레에 진한 테두리가 생겨서 그 줄을 뺐어요.

주의 캐릭터(`14:43`)는 눈에 걸린 그림자 필터(`Group 21`) 하나를 Chrome이 흰 얼룩으로 그려서 그 필터만 뺐어요.
뺀 결과는 Figma 화면과 눈으로 비교해 확인했어요.
"확인 불가" 캐릭터(`102:2566`)도 같은 이유로 눈의 그림자 필터(`Group 21`)를 뺐어요.
