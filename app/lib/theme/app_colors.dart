import 'package:flutter/painting.dart';

/// Figma에서 뽑은 색 토큰. 화면 코드에는 색 값을 직접 쓰지 않고 여기서 가져다 써요.
abstract final class AppColors {
  // Figma 변수 (main, Yellow, Red)
  static const main = Color(0xFF258BFF);
  static const yellow = Color(0xFFFFE714);
  static const red = Color(0xFFFF3355);

  /// 목록 행의 "주의" 글자에만 쓰는 조금 진한 노랑
  static const yellowText = Color(0xFFF3DC17);

  // 글자
  static const textPrimary = Color(0xFF3A3A3A);
  static const textBody = Color(0xFF787878);
  static const textLabel = Color(0xFF838383);
  static const textMuted = Color(0xFF999999);
  static const textCaption = Color(0xFFB2B2B2);
  static const textHint = Color(0xFFC5C5C5);
  static const gray = Color(0xFFC8C8C8);

  // 배경·선
  static const background = Color(0xFFFCFCFC);
  static const surface = Color(0xFFFFFFFF);
  static const chip = Color(0xFFF5F6F7);

  /// 필터 버튼이 선택됐을 때의 연한 파랑
  static const mainTint = Color(0xFFE3F1FF);
  static const toggleOff = Color(0xFFD9D9D9);
  static const iconPlaceholder = Color(0xFFBABABA);
  static const divider = Color(0xFFF5F6F7);
  static const dividerStrong = Color(0xFFF2F2F2);
  static const searchBorder = Color(0xFFF2F5FA);

  /// 바텀시트 뒤를 덮는 색: rgba(87, 88, 90, 0.4)
  static const barrier = Color(0x6657585A);

  // 그림자 (main 색에 투명도)
  static const chipShadow = Color(0x0D258BFF);
  static const gnbShadow = Color(0x08258BFF);
}
