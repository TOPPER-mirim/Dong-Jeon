import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';
import '../widgets/app_icons.dart';
import '../widgets/app_primary_button.dart';

/// 플로팅 캡처·녹화를 분석하기 전에 확인하는 화면 (T30).
///
/// 개인정보가 찍혔는지 보고 "이대로 검사하기"(true) 또는 "다시 찍기"(false)를 골라요.
/// 뒤로 가기는 null이에요. Figma에 없는 화면이라 앱의 공통 모양으로 만들었어요 (docs/design-map.md 확인 목록).
class CapturePreviewScreen extends StatelessWidget {
  const CapturePreviewScreen({
    super.key,
    required this.images,
    this.title = captureTitle,
    this.retake = retakeLabel,
    this.notices = const [],
    this.privacyBody = capturePrivacyBody,
  });

  /// 캡처 PNG (녹화면 고른 장면들). 메모리에만 있고 파일은 이미 지웠어요.
  final List<Uint8List> images;

  final String title;

  /// "다시 찍기" 버튼 문구
  final String retake;

  /// 버튼 위 안내 (녹화가 길어 앞부분만 검사할 때 등)
  final List<String> notices;

  /// 개인정보 확인 질문 아래 설명
  final String privacyBody;

  static const capturePrivacyBody =
      '보이면 가린 뒤 다시 찍어 주세요. 캡처는 분석에만 쓰고 기기에 저장하지 않아요.';

  static const captureTitle = '캡처한 화면';
  static const analyzeLabel = '이대로 검사하기';
  static const retakeLabel = '다시 찍기';

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.homeBackground,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 56,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: AppText.of(
                          20,
                          weight: AppText.semiBold,
                          color: AppColors.main,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 13,
                      child: IconButton(
                        tooltip: '뒤로가기',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: RotatedBox(
                          quarterTurns: 1,
                          child: SvgPicture.asset(AppIconAssets.arrowLeft),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screen,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.l),
                    child: ColoredBox(
                      color: AppColors.surface,
                      child: images.length == 1
                          ? Image.memory(
                              images.single,
                              fit: BoxFit.contain,
                              semanticLabel: title,
                              gaplessPlayback: true,
                            )
                          // 녹화: 고른 장면을 위에서 아래로 이어 보여줘요
                          : ListView.separated(
                              key: const ValueKey('preview-frames'),
                              itemCount: images.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppSpacing.m),
                              itemBuilder: (_, i) => Image.memory(
                                images[i],
                                fit: BoxFit.fitWidth,
                                semanticLabel: '장면 ${i + 1}',
                                gaplessPlayback: true,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.xl,
                  AppSpacing.screen,
                  AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '이름·전화번호·주소 같은 개인정보가 보이지 않나요?',
                      style: AppText.of(
                        16,
                        weight: AppText.semiBold,
                        color: AppColors.inputTitle,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      privacyBody,
                      style: AppText.of(14, color: AppColors.textBody),
                    ),
                    for (final notice in notices) ...[
                      const SizedBox(height: AppSpacing.m),
                      Text(
                        notice,
                        style: AppText.of(
                          14,
                          weight: AppText.semiBold,
                          color: AppColors.main,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    AppPrimaryButton(
                      label: analyzeLabel,
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
                    const SizedBox(height: AppSpacing.m),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textBody,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: Text(
                        retake,
                        style: AppText.of(15, color: AppColors.textBody),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
