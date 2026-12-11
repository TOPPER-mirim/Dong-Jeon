/// 카드마다 보여주는 관련 법 조항 (`prompts/rules.md` 8절과 같아야 해요. 계약 검사가 비교해요).
///
/// 결과 JSON에는 없고 카드의 `rule_id`·`field`로 찾아요. 고정 표라서 AI가 조항을 지어낼 수 없고,
/// 예전 기록과 사전 분석(catalog)에도 그대로 붙어요.
/// 법률 검토: 2026-12-11 선생님 검토 반영 (rules.md 8절).
class LegalBasis {
  const LegalBasis({
    required this.law,
    required this.article,
    required this.title,
    required this.plain,
  });

  /// 법 이름 (예: 개인정보 보호법)
  final String law;

  /// 조문 번호 (예: 제22조의2, 제15조 제2항)
  final String article;

  /// 조문 제목 (예: 아동의 개인정보 보호)
  final String title;

  /// 청소년 눈높이로 풀어 쓴 한두 문장
  final String plain;

  /// 화면에 보이는 인용 (예: 개인정보 보호법 제22조의2)
  String get citation => '$law $article';

  /// 카드에 맞는 조항. `rule_id` 표를 먼저 보고, 없으면 `field` 표를 봐요.
  static LegalBasis? find({required String ruleId, required String field}) =>
      byRule[ruleId] ?? byField[field];

  static const _pipa = '개인정보 보호법';
  static const _location = '위치정보의 보호 및 이용 등에 관한 법률';

  static const _locationUse = LegalBasis(
    law: _location,
    article: '제19조',
    title: '개인위치정보의 이용 또는 제공',
    plain: '위치정보를 쓰려면 약관에 적고 동의를 받아야 해요.',
  );

  /// 판정 규칙별 (항목 기본값보다 먼저)
  static const byRule = <String, LegalBasis>{
    'R-CI-01': LegalBasis(
      law: _pipa,
      article: '제24조의2',
      title: '주민등록번호 처리의 제한',
      plain: '주민등록번호는 동의를 받아도 안 되고, 법에서 허용한 경우에만 받을 수 있어요.',
    ),
    'R-CI-91': LegalBasis(
      law: _pipa,
      article: '제24조의2',
      title: '주민등록번호 처리의 제한',
      plain: '주민등록번호는 법에서 허용한 경우에만 받을 수 있어요. 휴대폰 본인인증은 법에서 정한 본인확인기관이 처리해요.',
    ),
    'R-CI-03': LegalBasis(
      law: _pipa,
      article: '제23조',
      title: '민감정보의 처리 제한',
      plain: '건강 같은 민감한 정보는 다른 동의와 따로 동의를 받거나 법에 근거가 있어야 쓸 수 있어요.',
    ),
    'R-CI-02': LegalBasis(
      law: _location,
      article: '제19조',
      title: '개인위치정보의 이용 또는 제공',
      plain: '위치정보는 약관에 적고 동의를 받아야 해요. 위치 없이도 쓸 수 있는 서비스라면 꼭 필수여야 하는지 살펴보세요.',
    ),
    'R-PU-01': LegalBasis(
      law: _pipa,
      article: '제22조 제1항·제5항',
      title: '동의를 받는 방법',
      plain: '광고·마케팅 동의는 다른 동의와 나눠서 받아야 하고, 동의하지 않아도 가입을 막으면 안 돼요.',
    ),
  };

  /// 항목별 기본값
  static const byField = <String, LegalBasis>{
    'collected_items': LegalBasis(
      law: _pipa,
      article: '제16조',
      title: '개인정보의 수집 제한',
      plain: '서비스에 꼭 필요한 정보만 모아야 해요. 선택 정보에 동의하지 않아도 가입을 막으면 안 돼요.',
    ),
    'purposes': LegalBasis(
      law: _pipa,
      article: '제15조 제2항',
      title: '개인정보의 수집·이용',
      plain: '동의를 받을 때는 무엇을 모으고, 어디에 쓰고, 얼마나 보관하는지 알려야 해요.',
    ),
    'retention': LegalBasis(
      law: _pipa,
      article: '제21조',
      title: '개인정보의 파기',
      plain: '필요 없어진 정보는 바로 파기해야 해요. 다른 법에서 보관하라고 정한 경우만 예외예요.',
    ),
    'third_party': LegalBasis(
      law: _pipa,
      article: '제17조',
      title: '개인정보의 제공',
      plain: '다른 회사에 정보를 주려면 누구에게, 무엇을, 왜, 얼마나 오래 주는지 알리고 동의를 받아야 해요.',
    ),
    'outsourcing': LegalBasis(
      law: _pipa,
      article: '제26조',
      title: '업무위탁에 따른 개인정보의 처리 제한',
      plain: '정보를 맡긴 업체를 공개하고, 그 업체가 정보를 안전하게 다루는지 관리해야 해요.',
    ),
    'overseas_transfer': LegalBasis(
      law: _pipa,
      article: '제28조의8 제1항',
      title: '개인정보의 국외 이전',
      plain: '정보를 해외로 옮기려면 따로 동의를 받거나, 어느 나라, 어느 회사로 무엇을 옮기는지 처리방침 등으로 알려야 해요.',
    ),
    // 맞춤형 광고는 개인정보 보호법, 광고 문자·알림은 정보통신망법 제50조 (카드가 하나라 설명에 함께 적어요)
    'ads_marketing': LegalBasis(
      law: _pipa,
      article: '제15조·제22조',
      title: '개인정보의 수집·이용, 동의를 받는 방법',
      plain: '맞춤형 광고에 내 정보를 쓰려면 알리고 따로 동의를 받아야 해요. 광고 문자·알림은 미리 동의한 사람에게만 보낼 수 있어요(정보통신망법 제50조).',
    ),
    'location': _locationUse,
    'children_under_14': LegalBasis(
      law: _pipa,
      article: '제22조의2',
      title: '아동의 개인정보 보호',
      plain: '만 14세 미만의 정보를 쓰려면 보호자(법정대리인)의 동의를 받아야 해요.',
    ),
    'withdrawal': LegalBasis(
      law: _pipa,
      article: '제37조·제38조 제4항',
      title: '개인정보의 처리정지 등, 권리행사의 방법 및 절차',
      plain: '동의는 언제든 철회할 수 있고, 회사는 원칙적으로 정보를 지체 없이 파기해야 해요. 철회하는 방법이 가입할 때보다 어려우면 안 돼요.',
    ),
  };
}
