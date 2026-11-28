import 'package:flutter/painting.dart';

import 'app_colors.dart';

/// 글자 스타일 토큰.
///
/// 본문은 Pretendard, 등급 이름은 Jalnan Gothic이에요. (assets/fonts/)
abstract final class AppText {
  static const String fontFamily = 'Pretendard';
  static const String titleFontFamily = 'JalnanGothic';

  /// Figma 공통 규칙: 줄 높이 1.5, 자간 -2%
  static TextStyle of(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.textPrimary,
    double height = 1.5,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: size * -0.02,
      leadingDistribution: TextLeadingDistribution.even,
    );
  }

  /// 신호등 등급 이름처럼 눈에 띄는 제목. 굵기는 한 가지뿐이에요.
  static TextStyle title(double size, {Color color = AppColors.textPrimary}) {
    return TextStyle(fontFamily: titleFontFamily, fontSize: size, color: color);
  }

  static const FontWeight regular = FontWeight.w400;
  static const FontWeight medium = FontWeight.w500;
  static const FontWeight semiBold = FontWeight.w600;
  static const FontWeight bold = FontWeight.w700;
}
