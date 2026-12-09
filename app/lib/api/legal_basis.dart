/// 카드마다 보여주는 관련 법 조항 (`prompts/rules.md` 8절과 같아야 해요. 계약 검사가 비교해요).
///
/// 결과 JSON에는 없고 카드의 `rule_id`·`field`로 찾아요. 고정 표라서 AI가 조항을 지어낼 수 없고,
/// 예전 기록과 사전 분석(catalog)에도 그대로 붙어요.
class LegalBasis {
  const LegalBasis({
    required this.law,
    required this.article,
    required this.title,
    required this.plain,
  });

  /// 법 이름 (예: 개인정보 보호법)
  final String law;

  /// 조문 번호 (예: 제22조의2)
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
  static const _network = '정보통신망 이용촉진 및 정보보호 등에 관한 법률';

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
      article: '제23조',
      title: '민감정보의 처리 제한',
      plain: '건강 같은 민감한 정보는 따로 동의를 받아야만 쓸 수 있어요.',
    ),
    'R-CI-02': _locationUse,
    'R-PU-01': LegalBasis(
      law: _pipa,
      article: '제22조',
      title: '동의를 받는 방법',
      plain: '동의는 내용마다 나눠서 받아야 해요. 선택 동의를 안 했다고 가입을 막으면 안 돼요.',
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
      article: '제15조',
      title: '개인정보의 수집·이용',
      plain: '정보를 모을 때는 어디에 쓰는지, 얼마나 보관하는지 알리고 동의를 받아야 해요.',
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
      plain: '다른 회사에 정보를 주려면 누구에게, 무엇을, 왜 주는지 알리고 동의를 받아야 해요.',
    ),
    'outsourcing': LegalBasis(
      law: _pipa,
      article: '제26조',
      title: '업무위탁에 따른 개인정보의 처리 제한',
      plain: '정보를 맡긴 업체를 공개하고, 그 업체가 정보를 안전하게 다루는지 관리해야 해요.',
    ),
    'overseas_transfer': LegalBasis(
      law: _pipa,
      article: '제28조의8',
      title: '개인정보의 국외 이전',
      plain: '정보를 해외로 옮기려면 따로 동의를 받는 등 법에서 정한 경우여야 해요.',
    ),
    'ads_marketing': LegalBasis(
      law: _network,
      article: '제50조',
      title: '영리목적의 광고성 정보 전송 제한',
      plain: '광고 문자·알림은 미리 동의한 사람에게만 보낼 수 있고, 동의를 취소하면 더 보내면 안 돼요.',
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
      article: '제37조',
      title: '개인정보의 처리정지 등',
      plain: '동의는 언제든 철회할 수 있고, 철회하면 회사는 정보를 지체 없이 파기해야 해요.',
    ),
  };
}
