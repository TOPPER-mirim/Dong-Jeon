import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';
import '../widgets/app_primary_button.dart';
import 'capture_preview_screen.dart';
import 'frame_select.dart';
import 'record_frames.dart';

/// 플로팅 녹화를 분석하기 전에 확인하는 화면 (T30).
///
/// 장면을 고르는 동안 기다림 → 고른 장면 확인 → "이대로 검사하기"(true) / "다시 녹화하기"(false).
/// 뒤로 가기는 null. 장면을 못 꺼내면 안내 후 "다시 녹화하기"만 있어요.
class RecordPreviewScreen extends StatelessWidget {
  const RecordPreviewScreen({super.key, required this.frames});

  /// 장면 고르기 결과 (null = 실패)
  final Future<RecordedFrames?> frames;

  static const title = '녹화한 화면';
  static const retakeLabel = '다시 녹화하기';
  static const loadingText = '녹화에서 약관이 보이는 장면을 고르고 있어요';
  static const failTitle = '녹화를 불러오지 못했어요';
  static const failText = '약관을 천천히 스크롤하며 다시 녹화해 주세요.';
  static const privacyBody =
      '보이면 가린 뒤 다시 녹화해 주세요. 녹화는 장면만 골라 분석에 쓰고 기기에 저장하지 않아요.';

  /// 10장을 넘어 앞부분만 검사할 때 (Dify 한 번에 파일 10개)
  static const truncatedNotice =
      '녹화가 길어서 앞부분 ${FrameSelect.maxFrames}장면만 검사해요. '
      '뒷부분이 궁금하면 그 부분만 다시 녹화하거나 링크로 검사해 주세요.';

  /// 너무 빨리 넘긴 곳이 있을 때
  static const gapNotice = '너무 빨리 넘긴 곳이 있어서 글이 빠졌을 수 있어요.';

  static String countLabel(int n) => '장면 $n장을 골랐어요';

  static List<String> noticesFor(RecordedFrames r) => [
    countLabel(r.images.length),
    if (r.truncated) truncatedNotice,
    if (r.hasGaps) gapNotice,
  ];

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<RecordedFrames?>(
      future: frames,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _Message(text: loadingText, loading: true);
        }
        final r = snapshot.data;
        if (r == null || r.images.isEmpty) {
          return const _Message(title: failTitle, text: failText);
        }
        return CapturePreviewScreen(
          images: r.images,
          title: title,
          retake: retakeLabel,
          notices: noticesFor(r),
          privacyBody: privacyBody,
        );
      },
    );
  }
}

/// 기다림·실패 안내
class _Message extends StatelessWidget {
  const _Message({this.title, required this.text, this.loading = false});

  final String? title;
  final String text;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.homeBackground,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.screen),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                if (loading)
                  const Center(child: CircularProgressIndicator())
                else
                  Text(
                    title!,
                    textAlign: TextAlign.center,
                    style: AppText.of(20, weight: AppText.bold),
                  ),
                const SizedBox(height: AppSpacing.xl),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: AppText.of(15, color: AppColors.textDesc),
                ),
                const Spacer(),
                if (!loading)
                  AppPrimaryButton(
                    label: RecordPreviewScreen.retakeLabel,
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
