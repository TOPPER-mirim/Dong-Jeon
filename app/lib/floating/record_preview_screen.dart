import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';
import '../widgets/app_icons.dart';
import '../widgets/app_primary_button.dart';
import 'capture_check_screen.dart';
import 'frame_select.dart';
import 'record_frames.dart';

/// 플로팅 녹화를 분석하기 전에 확인하는 화면 (T30, 최종 디자인 `269:6527` T47).
///
/// 장면을 고르는 동안 기다림 → 고른 장면 확인(눌러서 빼기) → "N장 검사 시작"([AnalyzeCaptures]) /
/// "다시 녹화"([RetakeCapture]). 닫기·뒤로 가기는 null. 장면을 못 꺼내면 안내 후 "다시 녹화"만 있어요.
class RecordPreviewScreen extends StatelessWidget {
  const RecordPreviewScreen({super.key, required this.frames});

  /// 장면 고르기 결과 (null = 실패)
  final Future<RecordedFrames?> frames;

  static const retakeLabel = '다시 녹화';
  static const removeHint = '눌러서 빼기';
  static const loadingText = '녹화에서 약관이 보이는 장면을 고르고 있어요';
  static const failTitle = '녹화를 불러오지 못했어요';
  static const failText = '약관을 천천히 스크롤하며 다시 녹화해 주세요.';

  /// 10장을 넘어 앞부분만 검사할 때 (Dify 한 번에 파일 10개)
  static const truncatedNotice =
      '녹화가 길어서 장면 ${FrameSelect.maxFrames}장만 골라 검사해요. '
      '꼭 봐야 할 부분이 빠졌다면 그 화면은 캡처로 더해 주세요.';

  /// 너무 빨리 넘긴 곳이 있을 때
  static const gapNotice = '너무 빨리 넘긴 곳이 있어서 글이 빠졌을 수 있어요.';

  static String countLabel(int kept, int total) => '검사할 장면 $kept/$total장';
  static String analyzeLabel(int n) => '$n장 ${CaptureCheckScreen.analyzeLabel}';

  static List<String> noticesFor(RecordedFrames r) => [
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
        return _RecordCheck(frames: r);
      },
    );
  }
}

class _RecordCheck extends StatefulWidget {
  const _RecordCheck({required this.frames});

  final RecordedFrames frames;

  @override
  State<_RecordCheck> createState() => _RecordCheckState();
}

class _RecordCheckState extends State<_RecordCheck> {
  /// 뺀 장면 번호
  final _removed = <int>{};

  /// 크게 보여줄 장면
  int _shown = 0;

  List<Uint8List> get _images => widget.frames.images;

  /// 0.25초마다 후보를 꺼내서, 후보 수로 녹화 길이를 어림해요.
  String get _duration {
    final seconds = (widget.frames.candidateCount * 0.25).round();
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _toggle(int i) => setState(() {
    if (!_removed.remove(i)) _removed.add(i);
    _shown = i;
  });

  @override
  Widget build(BuildContext context) {
    final kept = [
      for (final (i, image) in _images.indexed)
        if (!_removed.contains(i)) image,
    ];
    final notices = RecordPreviewScreen.noticesFor(widget.frames);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.homeBackground,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CheckHeader(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.screen,
                  AppSpacing.screen,
                  AppSpacing.screen,
                ),
                children: [
                  Center(
                    child: _BigPreview(
                      image: _images[_shown],
                      label: '장면 ${_shown + 1}',
                      duration: _duration,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          RecordPreviewScreen.countLabel(
                            kept.length,
                            _images.length,
                          ),
                          style: AppText.of(20, weight: AppText.bold),
                        ),
                      ),
                      Text(
                        RecordPreviewScreen.removeHint,
                        style: AppText.of(16, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.m),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = AppSpacing.s;
                      final width = (constraints.maxWidth - gap * 4) / 5;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final (i, image) in _images.indexed)
                            _SceneTile(
                              key: ValueKey('scene-$i'),
                              image: image,
                              number: i + 1,
                              width: width,
                              removed: _removed.contains(i),
                              onTap: () => _toggle(i),
                            ),
                        ],
                      );
                    },
                  ),
                  for (final notice in notices) ...[
                    const SizedBox(height: AppSpacing.screen),
                    InfoBox(notice),
                  ],
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.ml,
                  AppSpacing.screen,
                  AppSpacing.xl,
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 151,
                      child: CheckBottomButton(
                        RecordPreviewScreen.retakeLabel,
                        primary: false,
                        onPressed: () =>
                            Navigator.of(context).pop(const RetakeCapture([])),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.l),
                    Expanded(
                      flex: 198,
                      child: CheckBottomButton(
                        RecordPreviewScreen.analyzeLabel(kept.length),
                        primary: true,
                        onPressed: kept.isEmpty
                            ? null
                            : () => Navigator.of(
                                context,
                              ).pop(AnalyzeCaptures(kept)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 크게 보는 장면 + 녹화 길이 (Figma `269:6533`). 영상은 이미 지워서 다시 재생하지 않아요.
class _BigPreview extends StatelessWidget {
  const _BigPreview({
    required this.image,
    required this.label,
    required this.duration,
  });

  final Uint8List image;
  final String label;
  final String duration;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      height: 300,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(
              image,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              semanticLabel: label,
              gaplessPlayback: true,
            ),
            Positioned(
              right: AppSpacing.m,
              bottom: AppSpacing.m,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s,
                  vertical: AppSpacing.xxs,
                ),
                decoration: BoxDecoration(
                  color: AppColors.overlayDark,
                  borderRadius: BorderRadius.circular(AppRadius.s),
                ),
                child: Text(
                  duration,
                  semanticsLabel: '녹화 길이 $duration',
                  style: AppText.of(
                    14,
                    weight: AppText.semiBold,
                    color: AppColors.surface,
                    height: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 장면 하나. 누르면 빼고, 다시 누르면 넣어요 (Figma `269:6575`, 뺀 장면 `269:6583`).
class _SceneTile extends StatelessWidget {
  const _SceneTile({
    super.key,
    required this.image,
    required this.number,
    required this.width,
    required this.removed,
    required this.onTap,
  });

  final Uint8List image;
  final int number;
  final double width;
  final bool removed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: !removed,
      label: '장면 $number, ${removed ? '뺌' : '검사함'}',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: width,
          height: 62,
          decoration: BoxDecoration(
            color: AppColors.inputBorder,
            border: Border.all(color: AppColors.toggleOff),
            borderRadius: BorderRadius.circular(AppRadius.s),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(
                child: Image.memory(
                  image,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  cacheWidth: 200,
                  gaplessPlayback: true,
                ),
              ),
              if (removed)
                ColoredBox(
                  color: AppColors.sceneRemoved,
                  child: Center(
                    child: SvgPicture.asset(
                      AppIconAssets.closeSquare,
                      width: 14,
                      height: 14,
                      colorFilter: const ColorFilter.mode(
                        AppColors.surface,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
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
                    onPressed: () =>
                        Navigator.of(context).pop(const RetakeCapture([])),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
