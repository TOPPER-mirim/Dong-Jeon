import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';
import '../screens/analysis/analysis_assets.dart';
import '../widgets/app_icons.dart';
import 'capture_mask.dart';

/// 캡처 확인 화면에서 고른 것. 닫기·뒤로가기는 null이에요.
sealed class CaptureDecision {
  const CaptureDecision(this.images);

  /// 가린 부분을 칠한 캡처들
  final List<Uint8List> images;
}

/// "검사 시작"
final class AnalyzeCaptures extends CaptureDecision {
  const AnalyzeCaptures(super.images);
}

/// "+ 한 장 더": [images]를 들고 가입하던 앱으로 돌아가 한 장 더 찍어요.
final class AddCapture extends CaptureDecision {
  const AddCapture(super.images);
}

/// "다시 캡처": 보고 있던 장을 빼고([images]는 남은 장) 다시 찍어요.
final class RetakeCapture extends CaptureDecision {
  const RetakeCapture(super.images);
}

/// 플로팅 캡처를 검사하기 전에 개인정보를 가리는 화면 (Figma `269:6315`, T46).
///
/// 손가락으로 칠한 곳은 검사 전에 캡처에서 지워요. 여러 장이면 옆으로 넘겨 봐요.
class CaptureCheckScreen extends StatefulWidget {
  const CaptureCheckScreen({super.key, required this.images});

  /// 캡처 PNG. 메모리에만 있고 파일은 이미 지웠어요.
  final List<Uint8List> images;

  static const title = '검사 전에 확인해요';
  static const question = '이름·전화번호·이메일이 보이나요?';
  static const body = '보이면 손가락으로 칠해서 가려 주세요.\n가린 부분은 검사에 쓰지 않아요.';
  static const maskLabel = '가리기';
  static const undoLabel = '되돌리기';
  static const addLabel = '+ 한 장 더';
  static const retakeLabel = '다시 캡처';
  static const analyzeLabel = '검사 시작';

  /// 한 번에 검사할 수 있는 장 수 (Dify 파일 10개 제한)
  static const maxImages = 10;

  /// 칠하는 굵기 (화면 기준)
  static const brushWidth = 22.0;

  @override
  State<CaptureCheckScreen> createState() => _CaptureCheckScreenState();
}

class _CaptureCheckScreenState extends State<CaptureCheckScreen> {
  late final List<List<MaskStroke>> _strokes = [
    for (final _ in widget.images) <MaskStroke>[],
  ];

  /// 방금 찍은 장(마지막)부터 보여줘요.
  late int _page = widget.images.length - 1;
  late final _pages = PageController(initialPage: _page);
  bool _masking = true;
  bool _busy = false;

  int get _count => widget.images.length;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<List<Uint8List>> _masked({int? skip}) async {
    return [
      for (var i = 0; i < _count; i++)
        if (i != skip) await applyMask(widget.images[i], _strokes[i]),
    ];
  }

  Future<void> _finish(
    CaptureDecision Function(List<Uint8List>) decide, {
    int? skip,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      final images = await _masked(skip: skip);
      navigator.pop(decide(images));
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('가린 캡처를 만들지 못했어요. 다시 시도해 주세요.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strokes = _strokes[_page];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.homeBackground,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CheckHeader(page: _page + 1, count: _count),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.screen,
                  AppSpacing.screen,
                  28,
                ),
                child: PageView.builder(
                  controller: _pages,
                  // 칠하는 동안에는 옆으로 넘어가지 않게 해요.
                  physics: _masking
                      ? const NeverScrollableScrollPhysics()
                      : null,
                  itemCount: _count,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (_, i) => _MaskablePreview(
                    key: ValueKey('capture-$i'),
                    image: widget.images[i],
                    strokes: _strokes[i],
                    enabled: _masking && !_busy,
                    label: '캡처 ${i + 1}',
                    onChanged: () => setState(() {}),
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  0,
                  AppSpacing.screen,
                  AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      CaptureCheckScreen.question,
                      style: AppText.of(20, weight: AppText.bold, height: 1.2),
                    ),
                    const SizedBox(height: AppSpacing.s),
                    Text(
                      CaptureCheckScreen.body +
                          (_count > 1 ? '\n가리기를 끄면 옆으로 넘겨 볼 수 있어요.' : ''),
                      style: AppText.of(
                        16,
                        color: AppColors.textBody,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Row(
                      children: [
                        _ToolButton(
                          CaptureCheckScreen.maskLabel,
                          selected: _masking,
                          onPressed: () => setState(() => _masking = !_masking),
                        ),
                        const SizedBox(width: AppSpacing.l),
                        _ToolButton(
                          CaptureCheckScreen.undoLabel,
                          onPressed: strokes.isEmpty || _busy
                              ? null
                              : () => setState(strokes.removeLast),
                        ),
                        const SizedBox(width: AppSpacing.l),
                        _ToolButton(
                          CaptureCheckScreen.addLabel,
                          onPressed:
                              _count >= CaptureCheckScreen.maxImages || _busy
                              ? null
                              : () => _finish(AddCapture.new),
                        ),
                      ],
                    ),
                    const SizedBox(height: 40),
                    Row(
                      children: [
                        Expanded(
                          flex: 146,
                          child: CheckBottomButton(
                            CaptureCheckScreen.retakeLabel,
                            primary: false,
                            onPressed: _busy
                                ? null
                                : () => _finish(RetakeCapture.new, skip: _page),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.ml),
                        Expanded(
                          flex: 205,
                          child: CheckBottomButton(
                            _count > 1
                                ? '$_count장 ${CaptureCheckScreen.analyzeLabel}'
                                : CaptureCheckScreen.analyzeLabel,
                            primary: true,
                            onPressed: _busy
                                ? null
                                : () => _finish(AnalyzeCaptures.new),
                          ),
                        ),
                      ],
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

/// 상단 바: 닫기 + 제목 + 몇 번째 장 (Figma `272:9613`). 녹화 확인(T47)도 같이 써요.
class CheckHeader extends StatelessWidget {
  const CheckHeader({super.key, this.page, this.count});

  /// 둘 다 있으면 오른쪽에 "page/count"
  final int? page;
  final int? count;

  static const double _designHeight = 117;
  static const double _hitSize = 48;
  static const double _bottomPadding = 11;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Container(
      height: math.max(_designHeight, topInset + _hitSize + _bottomPadding),
      alignment: Alignment.bottomCenter,
      padding: const EdgeInsets.only(bottom: _bottomPadding),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        boxShadow: [
          BoxShadow(
            color: AppColors.gnbShadow,
            offset: Offset(0, 4),
            blurRadius: 5,
          ),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        height: _hitSize,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 글자를 크게 해도 닫기·장 수와 겹치지 않게 줄여요.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 64),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Semantics(
                  header: true,
                  child: Text(
                    CaptureCheckScreen.title,
                    style: AppText.of(
                      20,
                      weight: AppText.semiBold,
                      color: AppColors.main,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              child: IconButton(
                tooltip: '닫기',
                constraints: const BoxConstraints.tightFor(
                  width: _hitSize,
                  height: _hitSize,
                ),
                onPressed: () => Navigator.of(context).maybePop(),
                icon: SvgPicture.asset(
                  AppIconAssets.closeSquare,
                  width: 18,
                  height: 18,
                  colorFilter: const ColorFilter.mode(
                    AppColors.main,
                    BlendMode.srcIn,
                  ),
                ),
              ),
            ),
            if (page != null && count != null)
              Positioned(
                right: AppSpacing.screen,
                child: Text(
                  '$page/$count',
                  semanticsLabel: '$count장 중 $page번째',
                  style: AppText.of(14, color: AppColors.textMuted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 캡처 한 장 + 그 위에 칠한 획 (Figma `269:6322`)
class _MaskablePreview extends StatefulWidget {
  const _MaskablePreview({
    super.key,
    required this.image,
    required this.strokes,
    required this.enabled,
    required this.label,
    required this.onChanged,
  });

  final Uint8List image;
  final List<MaskStroke> strokes;
  final bool enabled;
  final String label;
  final VoidCallback onChanged;

  @override
  State<_MaskablePreview> createState() => _MaskablePreviewState();
}

class _MaskablePreviewState extends State<_MaskablePreview> {
  /// 원본 픽셀 크기. 읽기 전에는 칠할 수 없어요.
  Size? _size;

  @override
  void initState() {
    super.initState();
    imageSize(widget.image).then((size) {
      if (mounted) setState(() => _size = size);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final size = _size;
    return Center(
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.inputBorder),
          borderRadius: BorderRadius.circular(14),
        ),
        clipBehavior: Clip.antiAlias,
        child: size == null
            ? Image.memory(
                widget.image,
                fit: BoxFit.contain,
                semanticLabel: widget.label,
                gaplessPlayback: true,
              )
            : AspectRatio(
                aspectRatio: size.width / size.height,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // 화면 좌표 → 이미지 픽셀
                    final scale = size.width / constraints.maxWidth;
                    Offset toImage(Offset p) => p * scale;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: widget.enabled
                          ? (d) {
                              widget.strokes.add(
                                MaskStroke(
                                  width: CaptureCheckScreen.brushWidth * scale,
                                  points: [toImage(d.localPosition)],
                                ),
                              );
                              widget.onChanged();
                            }
                          : null,
                      onPanUpdate: widget.enabled
                          ? (d) {
                              if (widget.strokes.isEmpty) return;
                              widget.strokes.last.points.add(
                                toImage(d.localPosition),
                              );
                              widget.onChanged();
                            }
                          : null,
                      child: CustomPaint(
                        foregroundPainter: _StrokePainter(
                          widget.strokes,
                          1 / scale,
                          // 획이 늘 때마다 다시 그려요.
                          [for (final s in widget.strokes) s.points.length],
                        ),
                        child: Image.memory(
                          widget.image,
                          fit: BoxFit.fill,
                          semanticLabel: widget.label,
                          gaplessPlayback: true,
                        ),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

class _StrokePainter extends CustomPainter {
  _StrokePainter(this.strokes, this.scale, this.signature);

  final List<MaskStroke> strokes;
  final double scale;
  final List<int> signature;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(scale);
    paintMaskStrokes(canvas, strokes);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StrokePainter old) =>
      old.scale != scale || !_sameList(old.signature, signature);

  static bool _sameList(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// 가리기·되돌리기·한 장 더 (Figma `272:9623`)
class _ToolButton extends StatelessWidget {
  const _ToolButton(this.label, {this.selected = false, this.onPressed});

  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Expanded(
      child: Semantics(
        selected: selected,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            backgroundColor: selected
                ? AppColors.sectionTint
                : AppColors.surface,
            side: BorderSide(
              color: selected ? AppColors.main : AppColors.inputBorder,
            ),
            minimumSize: const Size.fromHeight(42),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.xl),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: AppText.of(
                14,
                weight: AppText.semiBold,
                color: selected
                    ? AppColors.main
                    : enabled
                    ? AppColors.tabTextOn
                    : AppColors.textCaption,
                height: 1.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 아래 버튼 두 개 (다시 캡처·녹화 / 검사 시작)
class CheckBottomButton extends StatelessWidget {
  const CheckBottomButton(
    this.label, {
    super.key,
    required this.primary,
    required this.onPressed,
  });

  final String label;
  final bool primary;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: primary ? AppColors.main : AppColors.restBackground,
        foregroundColor: primary ? AppColors.surface : AppColors.tabTextOn,
        minimumSize: const Size.fromHeight(54),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: AppText.fontFamily,
            fontSize: 17,
            fontWeight: AppText.bold,
          ),
        ),
      ),
    );
  }
}

/// 파란 안내 상자 (Figma `269:6618`)
class InfoBox extends StatelessWidget {
  const InfoBox(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: AppColors.sectionTint,
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: SvgPicture.asset(AnalysisAssets.info),
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Text(text, style: AppText.of(15, weight: AppText.semiBold)),
          ),
        ],
      ),
    );
  }
}
