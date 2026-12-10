# 웹 서비스 배포 (T31)

같은 Flutter 코드를 웹으로 빌드해 **누구나 URL로 쓰는 서비스**를 만든다. 아이폰·PC 사용자와 심사위원은 APK를 설치할 수 없기 때문이다.

## 웹에서 달라지는 것
| 기능 | 안드로이드 앱 | 웹 |
|---|---|---|
| 링크·텍스트·캡처 사진 분석 | ✅ | ✅ |
| 플로팅 버튼(캡처·화면 녹화) | ✅ | 숨김 (`FloatingButton.isSupported`가 false) |
| 갤러리 영상 | 장면 고르기 | **받지 않음**: "웹에서는 영상을 넣을 수 없어요…" 안내 (`checkFiles(allowVideo: false)`). 장면 고르기가 안드로이드 네이티브(MediaCodec)라서 |
| 넓은 화면(PC) | - | 모바일 폭(440)으로 가운데 정렬 (`MobileFrame`), 휴대폰 브라우저는 꽉 채움 |
| 분석 기록 | 기기 저장 | 브라우저 저장소(`shared_preferences` 웹 = localStorage). 같은 브라우저에서만 보임 |
| 로딩 4단계·분석 멈추기(T38) | ✅ | ✅ (`http` 1.6의 `BrowserClient`가 `fetch` 스트리밍·`AbortController` 사용) |

확인 (2026-12-10)
- `flutter build web --release` 성공
- Dify CORS: `api.dify.ai`의 `workflows/run`, `files/upload` 사전 요청(OPTIONS)에 `Access-Control-Allow-Origin`이 요청한 사이트 그대로 오고, `authorization`·`content-type` 헤더를 허용한다 → 브라우저에서 바로 호출 가능
- 한계: 탭을 닫으면 분석 멈추기를 보내지 못한다 (`docs/api.md` 1-5절)

## API 키 (꼭 지킬 것)
웹 빌드 결과물(`main.dart.js`)에는 `--dart-define` 값이 그대로 들어가서 **누구나 Dify 키를 볼 수 있다.**
1. **웹 전용 Dify 키**를 따로 만든다 (Dify Claude 앱 → API 접근 → 새 키). 문제가 생기면 이 키만 지우면 앱은 그대로 동작한다.
2. **Claude Console 워크스페이스 사용 한도**를 건다 (2026-12-10 설정함). 키가 새어 나가도 비용은 한도에서 멈춘다.
3. 키는 `app/dart_defines.web.json`에만 둔다. `.gitignore`의 `dart_defines*.json`에 걸려 커밋되지 않는다.
4. 대회가 끝나면 웹 키를 지우고 사이트를 내린다.

```json
{ "DIFY_BASE_URL": "https://api.dify.ai/v1", "DIFY_API_KEY": "(웹 전용 키)" }
```

## 빌드
```powershell
cd app
flutter build web --release --dart-define-from-file=dart_defines.web.json
```
결과물: `app/build/web/` 폴더 통째로 올린다.

로컬에서 미리 보기: `cd app/build/web` → `python -m http.server 8000` → 브라우저에서 `http://localhost:8000`

## 배포처: Vercel (결정 2026-12-10)
**서비스 주소: https://dongjeon.vercel.app** (2026-12-10 첫 배포)

키가 들어간 빌드 결과물은 레포에 커밋하지 않으므로, **PC에서 빌드한 `build/web` 폴더를 그대로 올린다** (호스팅 서버에서 Flutter를 빌드하지 않음).

| 후보 | 판단 |
|---|---|
| GitHub Pages | 레포가 private이라 무료 조직 플랜에서는 쓸 수 없음 |
| Render | Git 연결로 레포에서 빌드하는 방식 위주 → 빌드 서버에 Flutter 설치가 필요하고 키를 넣기도 번거로움 |
| Netlify | 폴더 끌어다 놓기로 가능. 팀이 익숙하지 않아 고르지 않음 |
| **Vercel** | 무료(Hobby). 팀이 써 본 서비스. `npx vercel deploy`로 빌드한 폴더를 바로 올림. 주소는 `○○.vercel.app` |

처음 올리기 (Node 필요)
```powershell
cd app\build\web
npx vercel deploy --prod
```
1. 처음이면 로그인(GitHub 계정 등, 브라우저가 열림)과 프로젝트 설정을 물어본다. 기본값으로 진행해도 된다.
2. 끝나면 `https://○○.vercel.app` 주소가 나온다. 프로젝트 이름은 Vercel 대시보드 → Settings에서 바꿀 수 있다.
3. `build/web/.vercel` 폴더(프로젝트 연결 정보)가 생기는데, `build/`는 커밋하지 않으므로 신경 쓰지 않는다.
   단, `flutter clean`이나 빌드로 이 폴더가 지워지면 다음 배포 때 같은 프로젝트를 다시 고르면 된다.

고친 뒤 다시 올리기: 다시 빌드 → `app\build\web`에서 `npx vercel deploy --prod`.
브라우저가 예전 버전을 보여 주면 새로고침(Ctrl+Shift+R).

## 확인 목록 (완료 조건)
- [ ] PC 크롬: URL 접속 → 링크 분석 → 결과
- [ ] 아이폰 사파리: URL 접속 → 캡처 사진 분석 → 결과
- [ ] 기록 탭에 남는지, 새로고침해도 남는지
- [ ] 분석 중 뒤로 가기 → Dify 로그에서 실행이 멈추는지
