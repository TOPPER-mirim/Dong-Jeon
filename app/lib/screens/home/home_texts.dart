/// 홈 화면에 고정으로 보여주는 문구.
///
/// 10가지 항목과 신호등 문구의 원본은 `prompts/fields.md`예요.
/// 원본을 고치면 여기도 고쳐요. 다르면 `flutter test`가 실패해요.
library;

import '../../theme/risk_level.dart';

class HomeFieldGuide {
  const HomeFieldGuide({
    required this.title,
    required this.description,
    required this.exampleLevel,
    required this.example,
  });

  final String title;
  final String description;

  /// 대표 예시의 등급
  final RiskLevel exampleLevel;

  /// `**등급 이름**`은 굵게 보여줘요.
  final String example;
}

/// "동전은 아래 10가지를 확인해요" (위에서부터 1번)
const homeFieldGuides = [
  HomeFieldGuide(
    title: '수집 항목',
    description: '앱이 나에게서 받아 가는 정보의 종류예요. 꼭 필요한 정보(필수)와 아닌 정보를 나눠서 보여줘요.',
    exampleLevel: RiskLevel.normal,
    example: '서비스에 필요한 최소 정보만 받으면 **보통**이에요.',
  ),
  HomeFieldGuide(
    title: '수집 목적',
    description: '받아 간 정보를 어디에 쓰는지예요. 목적이 분명하게 적혀 있어야 해요.',
    exampleLevel: RiskLevel.caution,
    example: '꼭 동의해야 하는 항목에 광고 목적이 섞여 있으면 **주의**예요.',
  ),
  HomeFieldGuide(
    title: '보유 기간',
    description: '내 정보를 얼마나 오래 갖고 있는지예요. 탈퇴한 뒤에도 남는 정보가 있는지 알려줘요.',
    exampleLevel: RiskLevel.caution,
    example: '탈퇴한 뒤에도 정보를 보관하면 **주의**예요.',
  ),
  HomeFieldGuide(
    title: '제3자 제공',
    description: '내 정보를 다른 회사가 자기 목적으로 쓰도록 넘겨주는지예요.',
    exampleLevel: RiskLevel.danger,
    example: '광고 목적으로 다른 회사에 정보를 넘기면 **위험**이에요.',
  ),
  HomeFieldGuide(
    title: '처리 위탁',
    description: '회사가 해야 할 일을 다른 업체에 맡기면서 내 정보를 함께 넘기는지예요.',
    exampleLevel: RiskLevel.caution,
    example: '배송처럼 일을 맡기려고 외부 업체에 정보를 넘기면 **주의**예요.',
  ),
  HomeFieldGuide(
    title: '국외 이전',
    description: '내 정보가 해외 서버나 해외 회사로 옮겨지는지예요.',
    exampleLevel: RiskLevel.caution,
    example: '어느 나라·회사로 옮기는지 적혀 있지 않으면 **주의**예요.',
  ),
  HomeFieldGuide(
    title: '맞춤형 광고 수신',
    description: '내 기록으로 광고를 골라 보여주거나, 광고 문자·알림을 보내는지예요.',
    exampleLevel: RiskLevel.caution,
    example: '광고 수신이 선택 동의에 들어 있으면 **주의**예요. 꺼도 가입할 수 있어요.',
  ),
  HomeFieldGuide(
    title: '위치 정보',
    description: '내가 어디 있는지 위치를 수집하는지, 왜 쓰는지예요.',
    exampleLevel: RiskLevel.normal,
    example: '선택 동의이고 쓰는 곳이 분명하면 **보통**이에요.',
  ),
  HomeFieldGuide(
    title: '만 14세 미만 아동 처리',
    description: '만 14세 미만도 가입할 수 있는지, 보호자 동의를 어떻게 받는지예요.',
    exampleLevel: RiskLevel.caution,
    example: '만 14세 미만 가입을 받는데 보호자 동의 방법이 없으면 **주의**예요.',
  ),
  HomeFieldGuide(
    title: '동의 철회 방법',
    description: '동의한 걸 나중에 취소하고 싶을 때 어떻게 하는지예요.',
    exampleLevel: RiskLevel.normal,
    example: '앱 안에서 바로 끌 수 있으면 **보통**이에요.',
  ),
];

/// "동전의 신호등은 이렇게 정해요". 문장마다 줄을 바꿔 보여줘요.
const homeSignalGuides = {
  RiskLevel.normal: ['서비스에 필요한 최소 정보만', '받고, 목적이 분명해요.'],
  RiskLevel.caution: ['법으로 정한 기간보다 오래 보관해요.', '마케팅 수신이 선택동의에 들어있어요.'],
  RiskLevel.danger: ['광고 목적으로 정보를 외부에 제공해요.', '필수 항목에 주민등록번호가 있어요.'],
};

/// "내 정보는 이렇게 다뤄져요" (제목, 설명 두 줄)
const homePrinciples = [
  (
    title: '로그인과 회원가입이 없어요',
    body: '이름, 이메일, 비밀번호를 만들 필요가 없어요.\n그래서 분석 결과가 내 계정에 묶이지 않아요.',
  ),
  (
    title: '꺼도 되는 항목은 저장되지 않아요',
    body: '‘이건 꺼도 돼요’에서 고른 상태는 서버에\n보내지도 않고 저장하지도 않아요.',
  ),
  (
    title: '분석 기록은 이 기기에만 남아요',
    body: '캡쳐 이미지나 링크 등은 저장하지 않아요.\n앱 이름과 날짜, 판정 결과만 저장해요.',
  ),
];
