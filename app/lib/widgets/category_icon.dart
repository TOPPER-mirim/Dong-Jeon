import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../api/analysis_result.dart';
import '../theme/app_colors.dart';
import 'app_icons.dart';

/// 카테고리 그림 (Figma `269:6101`)
Widget _glyph(AppCategory category, double size) => SvgPicture.asset(
  switch (category) {
    AppCategory.shopping => AppIconAssets.categoryShopping,
    AppCategory.sns => AppIconAssets.categorySns,
    AppCategory.game => AppIconAssets.categoryGame,
    AppCategory.study => AppIconAssets.categoryStudy,
    AppCategory.etc => AppIconAssets.categoryEtc,
  },
  width: size,
  height: size,
);

/// 동종 앱 비교 탭의 동그란 카테고리 아이콘 (60×60, 그림 33)
class CategoryBadge extends StatelessWidget {
  const CategoryBadge(this.category, {super.key});

  final AppCategory category;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 60,
        height: 60,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: AppColors.numberBadge,
          shape: BoxShape.circle,
        ),
        child: _glyph(category, category == AppCategory.shopping ? 33 : 32),
      ),
    );
  }
}

/// 앱 아이콘이 없을 때 앱 목록 행에 대신 넣는 카테고리 아이콘.
/// 크기는 부모(48×48 둥근 상자)를 채우고, 그림은 가운데 26.
class CategoryAppIcon extends StatelessWidget {
  const CategoryAppIcon(this.category, {super.key});

  final AppCategory category;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ColoredBox(
        color: AppColors.numberBadge,
        child: Center(child: _glyph(category, 26)),
      ),
    );
  }
}
