import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';
import 'app_icons.dart';

/// 필터 버튼 36×36 (Figma BTN_Filter `43:1829`)
///
/// 필터 칩 줄 끝에 두고, 필터가 적용돼 있으면 [selected]를 true로 넘겨요.
class AppFilterButton extends StatelessWidget {
  const AppFilterButton({
    super.key,
    required this.selected,
    required this.onTap,
  });

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '필터',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.mainTint : AppColors.chip,
            shape: BoxShape.circle,
          ),
          child: SvgPicture.asset(
            selected ? AppIconAssets.filterOn : AppIconAssets.filter,
          ),
        ),
      ),
    );
  }
}
