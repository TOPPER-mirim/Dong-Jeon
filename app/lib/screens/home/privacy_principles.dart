import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import 'home_assets.dart';
import 'home_texts.dart';

/// 개인정보를 어떻게 다루는지 알려주는 3개 원칙
class PrivacyPrinciples extends StatelessWidget {
  const PrivacyPrinciples({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final principle in homePrinciples)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.screen),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.principleLine),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 첫 줄 글자 높이의 가운데에 맞춰요.
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: SvgPicture.asset(HomeAssets.check),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        principle.title,
                        style: AppText.of(
                          20,
                          weight: AppText.semiBold,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.m),
                Padding(
                  padding: const EdgeInsets.only(left: 26),
                  child: Text(
                    principle.body,
                    style: AppText.of(16, color: AppColors.textBody),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
