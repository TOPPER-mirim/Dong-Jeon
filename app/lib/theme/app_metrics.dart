/// 간격 토큰 (Figma 프레임 폭 402 기준)
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double s = 6;
  static const double m = 8;
  static const double ml = 10;
  static const double l = 12;
  static const double xl = 16;
  static const double xxl = 24;
  static const double xxxl = 32;

  /// 화면 좌우 여백: (402 - 362) / 2
  static const double screen = 20;
}

/// 모서리 토큰
abstract final class AppRadius {
  /// 홈의 제목표, 입력 탭의 선택 칸
  static const double s = 8;

  /// 버튼, 앱 아이콘, 원문 상자
  static const double m = 12;

  /// 앱 이름 입력칸
  static const double ml = 10;

  /// 홈의 아코디언
  static const double l = 16;

  /// 홈의 검사 입력 카드
  static const double xl = 20;

  /// 바텀시트 위쪽
  static const double sheet = 20;

  /// 칩, 탭, 검색창
  static const double pill = 999;
}
