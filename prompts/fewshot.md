# 추출 few-shot 예시 (T03)

추출 프롬프트(T06)의 "예시" 부분에 붙인다. 각 예시는 **원문 일부 → 해당 항목만의 출력**이다 (전체 스키마는 `prompts/schema.json`).

> ⚠️ 아래 원문은 처리방침에 흔히 쓰이는 표현을 본떠 **팀이 만든 예시 문장**이다.
> 정답 데이터(D 묶음)를 만들면서 실제 앱 처리방침 문장을 찾으면 같은 형식으로 추가하고, 출처(앱 이름, 확인 날짜)를 적는다.
> 정확도 평가(T15)에서 틀린 유형이 나오면 그 유형의 예시를 여기에 추가한다 (T16).

---

## A. 제3자 제공

### A-1. 광고 목적 제공 (선택)
원문:
```
제6조 (개인정보의 제3자 제공)
② 회사는 이용자가 동의한 경우 맞춤형 광고를 위하여 휴대전화번호와 관심사 정보를 제휴 광고사 2곳에 제공합니다. 이 동의는 선택 사항입니다.
```
출력:
```json
{ "third_party": {
  "found": true,
  "evidence": [{ "text": "회사는 이용자가 동의한 경우 맞춤형 광고를 위하여 휴대전화번호와 관심사 정보를 제휴 광고사 2곳에 제공합니다.", "article": "제6조 ②" },
               { "text": "이 동의는 선택 사항입니다.", "article": "제6조 ②" }],
  "provides": true, "has_legal_exception": false,
  "recipients": [{ "name": "제휴 광고사 2곳", "count": 2, "purpose": "맞춤형 광고", "purpose_type": "ads",
                   "data_items": ["휴대전화번호", "관심사 정보"], "data_types": ["contact", "behavior"], "required": false, "period_text": null }]
} }
```

### A-2. 오픈마켓 판매자에게 제공 (서비스 목적, 필수)
원문:
```
회사는 주문한 상품의 배송과 교환·환불 처리를 위하여 구매자의 이름, 연락처, 배송지 주소를 해당 상품의 판매자에게 제공합니다.
```
출력:
```json
{ "third_party": {
  "found": true,
  "evidence": [{ "text": "회사는 주문한 상품의 배송과 교환·환불 처리를 위하여 구매자의 이름, 연락처, 배송지 주소를 해당 상품의 판매자에게 제공합니다.", "article": null }],
  "provides": true, "has_legal_exception": false,
  "recipients": [{ "name": "해당 상품의 판매자", "purpose": "배송, 교환·환불 처리", "purpose_type": "service",
                   "data_items": ["이름", "연락처", "배송지 주소"], "data_types": ["identity", "contact"], "required": true, "period_text": null }]
} }
```
판단 근거: 판매자는 회사 대신 일하는 게 아니라 **자기 판매 거래**를 위해 정보를 쓴다 → 제3자 제공. 가입에 동의 여부를 묻지 않으므로 필수.

### A-3. 제공하지 않음 + 법령 예외
원문:
```
제3조 회사는 이용자의 개인정보를 이 처리방침에서 알린 범위 안에서만 이용하며, 이용자의 사전 동의 없이 제3자에게 제공하지 않습니다. 다만 법령에 따라 요구되는 경우는 예외로 합니다.
```
출력:
```json
{ "third_party": {
  "found": true,
  "evidence": [{ "text": "회사는 이용자의 개인정보를 이 처리방침에서 알린 범위 안에서만 이용하며, 이용자의 사전 동의 없이 제3자에게 제공하지 않습니다.", "article": "제3조" },
               { "text": "다만 법령에 따라 요구되는 경우는 예외로 합니다.", "article": "제3조" }],
  "provides": false, "has_legal_exception": true, "recipients": []
} }
```

## B. 처리 위탁

### B-1. 배송·결제 위탁
원문:
```
제4조 (개인정보 처리의 위탁) ① 회사는 다음과 같이 개인정보 처리 업무를 위탁하고 있습니다. 수탁자: ○○로지스 / 위탁 업무: 상품 배송, 수탁자: △△페이먼츠 / 위탁 업무: 결제 처리
```
출력:
```json
{ "outsourcing": {
  "found": true,
  "evidence": [{ "text": "회사는 다음과 같이 개인정보 처리 업무를 위탁하고 있습니다.", "article": "제4조 ①" },
               { "text": "수탁자: ○○로지스 / 위탁 업무: 상품 배송, 수탁자: △△페이먼츠 / 위탁 업무: 결제 처리", "article": "제4조 ①" }],
  "contractors": [{ "name": "○○로지스", "task": "상품 배송", "task_type": "delivery" },
                  { "name": "△△페이먼츠", "task": "결제 처리", "task_type": "payment" }]
} }
```

### B-2. 문자 발송 대행
원문:
```
회사는 인증번호 및 주문 알림 문자 발송을 위하여 □□메시징에 휴대전화번호 처리를 위탁합니다.
```
출력:
```json
{ "outsourcing": {
  "found": true,
  "evidence": [{ "text": "회사는 인증번호 및 주문 알림 문자 발송을 위하여 □□메시징에 휴대전화번호 처리를 위탁합니다.", "article": null }],
  "contractors": [{ "name": "□□메시징", "task": "인증번호 및 주문 알림 문자 발송", "task_type": "messaging" }]
} }
```

### B-3. 국내 리전 클라우드 (국외 이전 아님)
원문:
```
회사는 서비스 운영을 위하여 Amazon Web Services에 서버 운영을 위탁하며, 개인정보는 서울 리전에 저장됩니다.
```
출력:
```json
{ "outsourcing": {
  "found": true,
  "evidence": [{ "text": "회사는 서비스 운영을 위하여 Amazon Web Services에 서버 운영을 위탁하며, 개인정보는 서울 리전에 저장됩니다.", "article": null }],
  "contractors": [{ "name": "Amazon Web Services", "task": "서버 운영", "task_type": "infrastructure" }]
} }
```
판단 근거: 해외 회사지만 **저장 위치가 국내라고 명시** → `overseas_transfer`에 넣지 않는다.

## C. 국외 이전

### C-1. 해외 클라우드 보관 (연락처 포함, 필수)
원문:
```
제6조 ① 회사는 서비스 데이터 보관을 위하여 이용자의 이름, 휴대전화번호, 이메일을 미국에 있는 ◇◇클라우드의 서버로 이전합니다.
```
출력:
```json
{ "overseas_transfer": {
  "found": true,
  "evidence": [{ "text": "회사는 서비스 데이터 보관을 위하여 이용자의 이름, 휴대전화번호, 이메일을 미국에 있는 ◇◇클라우드의 서버로 이전합니다.", "article": "제6조 ①" }],
  "transfers": [{ "recipient": "◇◇클라우드", "country": "미국", "data_items": ["이름", "휴대전화번호", "이메일"],
                  "data_types": ["identity", "contact"], "purpose": "서비스 데이터 보관", "purpose_type": "service", "required": true }]
} }
```

### C-2. 해외 고객센터 위탁 (위탁 + 국외 이전 동시)
원문:
```
회사는 고객 상담 업무를 필리핀에 있는 ☆☆서포트에 위탁하며, 상담에 필요한 이름과 주문 내역이 이전됩니다.
```
출력 (두 항목 모두):
```json
{ "outsourcing": {
    "found": true,
    "evidence": [{ "text": "회사는 고객 상담 업무를 필리핀에 있는 ☆☆서포트에 위탁하며, 상담에 필요한 이름과 주문 내역이 이전됩니다.", "article": null }],
    "contractors": [{ "name": "☆☆서포트", "task": "고객 상담", "task_type": "customer_service" }] },
  "overseas_transfer": {
    "found": true,
    "evidence": [{ "text": "회사는 고객 상담 업무를 필리핀에 있는 ☆☆서포트에 위탁하며, 상담에 필요한 이름과 주문 내역이 이전됩니다.", "article": null }],
    "transfers": [{ "recipient": "☆☆서포트", "country": "필리핀", "data_items": ["이름", "주문 내역"],
                    "data_types": ["identity", "behavior"], "purpose": "고객 상담", "purpose_type": "service", "required": null }] } }
```
판단 근거: 필수/선택이 적혀 있지 않으므로 `required: null`.

### C-3. 해외 광고 플랫폼에 제공 (제3자 제공 + 국외 이전 동시)
원문:
```
회사는 맞춤형 광고를 위하여 기기 광고 식별자와 앱 이용 기록을 싱가포르에 있는 ▽▽애즈에 제공합니다(선택).
```
출력 (두 항목 모두):
```json
{ "third_party": {
    "found": true,
    "evidence": [{ "text": "회사는 맞춤형 광고를 위하여 기기 광고 식별자와 앱 이용 기록을 싱가포르에 있는 ▽▽애즈에 제공합니다(선택).", "article": null }],
    "provides": true, "has_legal_exception": false,
    "recipients": [{ "name": "▽▽애즈", "purpose": "맞춤형 광고", "purpose_type": "ads", "data_items": ["기기 광고 식별자", "앱 이용 기록"],
                     "data_types": ["device", "behavior"], "required": false, "period_text": null }] },
  "overseas_transfer": {
    "found": true,
    "evidence": [{ "text": "회사는 맞춤형 광고를 위하여 기기 광고 식별자와 앱 이용 기록을 싱가포르에 있는 ▽▽애즈에 제공합니다(선택).", "article": null }],
    "transfers": [{ "recipient": "▽▽애즈", "country": "싱가포르", "data_items": ["기기 광고 식별자", "앱 이용 기록"],
                    "data_types": ["device", "behavior"], "purpose": "맞춤형 광고", "purpose_type": "ads", "required": false }] } }
```

## D. 반례 (원문 표현과 실제가 다른 경우)

### D-1. "위탁"이라고 썼지만 실질은 제3자 제공
원문:
```
회사는 회원 관리 업무를 제휴사 ◎◎에 위탁하며, ◎◎는 위탁받은 정보를 자사 상품 안내에 활용할 수 있습니다.
```
출력:
```json
{ "third_party": {
  "found": true,
  "evidence": [{ "text": "회사는 회원 관리 업무를 제휴사 ◎◎에 위탁하며, ◎◎는 위탁받은 정보를 자사 상품 안내에 활용할 수 있습니다.", "article": null }],
  "provides": true, "has_legal_exception": false,
  "recipients": [{ "name": "◎◎", "purpose": "자사 상품 안내", "purpose_type": "marketing", "data_items": [], "data_types": [], "required": null, "period_text": null }]
} }
```
판단 근거: 받는 회사가 **자기 상품 안내**에 쓴다 → 위탁이 아니라 제3자 제공. 원문에 위탁 표현이 있으니 `outsourcing`에도 함께 넣어도 되지만, `third_party`는 반드시 넣는다. 항목명이 없으면 빈 배열 (지어내지 않음).

### D-2. "제공"이라고 썼지만 실질은 위탁
원문:
```
회사는 상품 배송을 위하여 배송 업체에 이름, 주소, 전화번호를 제공하며, 배송 업체는 배송 완료 후 정보를 파기합니다.
```
출력:
```json
{ "outsourcing": {
  "found": true,
  "evidence": [{ "text": "회사는 상품 배송을 위하여 배송 업체에 이름, 주소, 전화번호를 제공하며, 배송 업체는 배송 완료 후 정보를 파기합니다.", "article": null }],
  "contractors": [{ "name": "배송 업체", "task": "상품 배송", "task_type": "delivery" }]
} }
```
판단 근거: 배송 업체는 **회사의 배송 업무를 대신**하고 끝나면 파기한다 → 위탁. 받는 쪽이 자기 목적으로 쓴다는 내용이 있으면 제3자 제공으로 바꾼다.

## E. 필수/선택과 동의 화면

### E-1. 동의 화면 캡처
화면:
```
☐ 전체 동의
☑ (필수) 서비스 이용약관 동의
☑ (필수) 개인정보 수집·이용 동의
☐ (선택) 마케팅 정보 수신 동의
☐ (선택) 위치 기반 서비스 이용 동의
```
출력:
```json
{ "consent_items": [
  { "id": "c1", "label": "서비스 이용약관 동의", "required": true, "checked_by_default": true, "related_fields": [] },
  { "id": "c2", "label": "개인정보 수집·이용 동의", "required": true, "checked_by_default": true, "related_fields": ["collected_items", "purposes", "retention"] },
  { "id": "c3", "label": "마케팅 정보 수신 동의", "required": false, "checked_by_default": false, "related_fields": ["ads_marketing"] },
  { "id": "c4", "label": "위치 기반 서비스 이용 동의", "required": false, "checked_by_default": false, "related_fields": ["location"] }
] }
```
판단 근거: "전체 동의"는 동의 항목이 아니라 버튼이라 넣지 않는다. `checked_by_default`는 화면에 체크 상태가 보일 때만.

### E-2. 보유 기간 환산
원문:
```
제7조 ① 회사는 이용자가 탈퇴한 뒤에도 관계 법령에 따라 결제 및 재화 공급 기록을 5년간 보관합니다.
② 서비스 이용 기록은 탈퇴 후 1년간 보관합니다.
```
출력:
```json
{ "retention": {
  "found": true,
  "evidence": [{ "text": "회사는 이용자가 탈퇴한 뒤에도 관계 법령에 따라 결제 및 재화 공급 기록을 5년간 보관합니다.", "article": "제7조 ①" },
               { "text": "서비스 이용 기록은 탈퇴 후 1년간 보관합니다.", "article": "제7조 ②" }],
  "items": [
    { "data": "결제 및 재화 공급 기록", "period_text": "5년간", "period_months": 60, "after_withdrawal": true, "legal_basis": "관계 법령" },
    { "data": "서비스 이용 기록", "period_text": "탈퇴 후 1년간", "period_months": 12, "after_withdrawal": true, "legal_basis": null }
  ]
} }
```
판단 근거: 두 번째는 법령 근거가 없다 → `legal_basis: null` (판정에서 R-RE-02 주의).

### E-3. 찾을 수 없는 항목
원문에 만 14세 미만 내용이 없을 때:
```json
{ "children_under_14": { "found": false, "evidence": [], "accepts_children": null, "guardian_consent": null, "method": null } }
```
판단 근거: 없다고 **추측해서** `accepts_children: false`로 채우지 않는다.
