import 'package:flutter/widgets.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';

/// 하늘색 제목표 + 내용. 홈과 결과 요약 탭에서 써요.
class HomeSection extends StatelessWidget {
  const HomeSection({
    super.key,
    required this.title,
    required this.child,
    this.leading,
    this.gap = AppSpacing.screen,
  });

  final String title;

  /// 제목표 안, 글자 앞에 놓는 장식
  final Widget? leading;

  final Widget child;

  /// 제목표와 내용 사이 간격
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.ml),
            decoration: BoxDecoration(
              color: AppColors.sectionTint,
              borderRadius: BorderRadius.circular(AppRadius.s),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(width: AppSpacing.ml),
                ],
                Flexible(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: AppText.of(17, color: AppColors.main, height: 1.2),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: gap),
        child,
      ],
    );
  }
}
