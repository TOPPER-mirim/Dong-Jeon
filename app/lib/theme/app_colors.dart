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

  /// 끄기 항목 행의 설명
  static const textDesc = Color(0xFF5D5D5D);
  static const textLabel = Color(0xFF838383);
  static const textMuted = Color(0xFF999999);
  static const textCaption = Color(0xFFB2B2B2);
  static const textHint = Color(0xFFC5C5C5);
  static const gray = Color(0xFFC8C8C8);

  // 홈 (Figma `20:180`)
  static const homeBackground = Color(0xFFF8F8F8);
  static const sectionTint = Color(0xFFE4F5FE);
  static const inputTitle = Color(0xFF2D2D2D);
  static const tabTrack = Color(0xFFECEEF2);
  static const tabTextOn = Color(0xFF4B5563);
  static const tabTextOff = Color(0xFF8A909A);
  static const dashedBorder = Color(0xFFC2C7CC);
  static const cardDark = Color(0xFF2A2A2C);
  static const textOnDark = Color(0xFFFEFEFE);
  static const principleLine = Color(0xFFE2E2E2);
  static const numberBadge = Color(0xFFF2F7FD);
  static const accordionTitle = Color(0xFF474747);
  static const cardShadow = Color(0x0A000000);

  // 로딩 (Figma `21:316`)
  static const loadingStepOff = Color(0xCCFFFFFF);

  /// 단계 상자의 안쪽 그림자: rgba(0, 119, 255, 0.24)
  static const loadingStepShadow = Color(0x3D0077FF);

  /// 진행 중인 단계의 바깥 그림자, "4단계 중 N단계" 글자, 오래 걸릴 때 안내 카드 (Figma `270:3155`, `270:3256`)
  static const loadingCurrentShadow = Color(0x590077FF);
  static const loadingCount = Color(0xE0FFFFFF);
  static const loadingNotice = Color(0xF0FFFFFF);

  // 동종 앱 비교의 "평균" 막대 (Figma `56:1398`)
  static const barTrack = Color(0xFFE4E4E4);
  static const barAverage = Color(0xFFBFBFBF);

  // 비교 배지 바탕 (Figma `269:5967`, `269:6013`)
  static const badgeMore = Color(0xFFFFF0F3);
  static const badgeLess = Color(0xFFEAF4FF);
  static const badgeSimilar = Color(0xFFF2F4F6);

  /// 근거 시트의 상자·줄, 종류 고르기 칸의 테두리 (Figma `269:6706`, `269:6101`)
  static const boxBorder = Color(0xFFECEEF0);
  static const boxDashed = Color(0xFFD5D9DE);

  /// 앱 이름 입력칸 테두리, "나중에" 버튼 바탕 (Figma `269:7978`)
  static const inputBorder = Color(0xFFE5E8EB);
  static const restBackground = Color(0xFFF2F4F6);

  /// 녹화 확인의 녹화 길이 배지, 뺀 장면 덮개 (Figma `269:6571`, `269:6587`)
  static const overlayDark = Color(0xCC3A3A3A);
  static const sceneRemoved = Color(0x66000000);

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
