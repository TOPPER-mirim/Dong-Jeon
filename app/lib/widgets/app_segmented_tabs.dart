import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';

/// 알약 모양 탭 (결과 탭 Figma `53:4152`)
class AppSegmentedTabs extends StatelessWidget {
  const AppSegmentedTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelect,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  /// 디자인의 탭 하나 폭
  static const double _tabWidth = 118;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final (index, label) in labels.indexed)
          Flexible(
            child: Semantics(
              button: true,
              selected: index == selectedIndex,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelect(index),
                child: Container(
                  width: _tabWidth,
                  padding: const EdgeInsets.all(AppSpacing.ml),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: index == selectedIndex ? AppColors.main : null,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: AppText.of(
                        18,
                        weight: index == selectedIndex
                            ? AppText.bold
                            : AppText.semiBold,
                        color: index == selectedIndex
                            ? AppColors.surface
                            : AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
