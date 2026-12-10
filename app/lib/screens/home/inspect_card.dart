import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../api/analysis_input.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_primary_button.dart';
import 'home_assets.dart';
import 'input_validation.dart';
import 'media_picker.dart';

enum InspectTab {
  file('파일 첨부'),
  link('링크'),
  text('텍스트');

  const InspectTab(this.label);

  final String label;
}

/// "무엇을 분석할까요?" 카드. 파일·링크·텍스트 중 하나로 분석을 시작해요.
///
/// 입력한 내용은 화면에만 들고 있고 저장하지 않아요.
class InspectCard extends StatefulWidget {
  const InspectCard({
    super.key,
    required this.onStart,
    this.pickMedia = pickMediaFromGallery,
    this.allowVideo = !kIsWeb,
  });

  final ValueChanged<AnalysisInput> onStart;
  final PickMedia pickMedia;

  /// 갤러리 영상을 받을지. 웹은 장면 고르기(안드로이드 네이티브)가 없어서 받지 않아요.
  final bool allowVideo;

  /// 탭마다 같은 높이를 써서 탭을 옮겨도 아래 내용이 흔들리지 않게 해요.
  static const double areaHeight = 216;

  /// 파일 고르기 버튼 아래 안내 (디자인 문구 그대로)
  static const uploadHint = '비디오/이미지 업로드가 가능합니다.';

  /// 웹은 영상을 받지 않아요 (T31)
  static const uploadHintWeb = '이미지 업로드가 가능합니다.';

  /// 캡처·붙여넣기 전에 보여주는 안내
  static const captureNotice = '캡처하기 전에 이름·전화번호 같은 개인정보는 가려 주세요.';
  static const pasteNotice = '붙여 넣기 전에 이름·전화번호 같은 개인정보는 지워 주세요.';

  @override
  State<InspectCard> createState() => _InspectCardState();
}

class _InspectCardState extends State<InspectCard> {
  InspectTab _tab = InspectTab.file;

  final _link = TextEditingController();
  final _text = TextEditingController();
  List<UploadFile> _files = const [];
  String? _fileError;
  String? _linkError;
  bool _picking = false;

  @override
  void dispose() {
    _link.dispose();
    _text.dispose();
    super.dispose();
  }

  void _select(InspectTab tab) {
    FocusScope.of(context).unfocus();
    setState(() => _tab = tab);
  }

  Future<void> _pick() async {
    if (_picking) return;
    setState(() => _picking = true);
    List<UploadFile>? picked;
    String? error;
    try {
      picked = await widget.pickMedia();
    } catch (_) {
      // 예외 문자열에는 파일 경로가 섞일 수 있어서 보여주지 않아요.
      error = '파일을 가져오지 못했어요. 다시 골라 주세요.';
    }
    if (!mounted) return;
    setState(() {
      _picking = false;
      // 고르지 않고 닫으면 이전 상태를 그대로 둬요.
      if (picked != null && picked.isEmpty) return;
      if (picked != null) {
        error = checkFiles(picked, allowVideo: widget.allowVideo);
        if (error == null) _files = picked;
      }
      _fileError = error;
    });
  }

  void _removeFile(int index) {
    setState(() {
      _files = [..._files]..removeAt(index);
      _fileError = null;
    });
  }

  void _startLink() {
    final url = normalizeUrl(_link.text);
    setState(() {
      _linkError = url == null ? '링크 모양이 아니에요. 주소를 다시 확인해 주세요.' : null;
    });
    if (url != null) _start(UrlInput(url));
  }

  void _start(AnalysisInput input) {
    FocusScope.of(context).unfocus();
    widget.onStart(input);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(17, 20, 17, 17),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '무엇을 분석할까요?',
            style: AppText.of(18, color: AppColors.inputTitle, height: 1.2),
          ),
          const SizedBox(height: AppSpacing.xl),
          _InputTabs(selected: _tab, onSelect: _select),
          const SizedBox(height: AppSpacing.xl),
          ...switch (_tab) {
            InspectTab.file => _fileTab(),
            InspectTab.link => _linkTab(),
            InspectTab.text => _textTab(),
          },
        ],
      ),
    );
  }

  List<Widget> _fileTab() {
    return [
      CustomPaint(
        foregroundPainter: const _DashedBorderPainter(),
        child: SizedBox(
          height: InspectCard.areaHeight,
          child: _files.isEmpty
              ? _EmptyUpload(
                  onPick: _picking ? null : _pick,
                  allowVideo: widget.allowVideo,
                )
              : _SelectedFiles(
                  files: _files,
                  onRemove: _removeFile,
                  onPickAgain: _picking ? null : _pick,
                ),
        ),
      ),
      if (_fileError != null) _ErrorText(_fileError!),
      const _Notice(InspectCard.captureNotice),
      if (_files.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.l),
        AppPrimaryButton(
          label: '분석 시작',
          onPressed: _picking ? null : () => _start(toFileInput(_files)),
        ),
      ],
    ];
  }

  List<Widget> _linkTab() {
    return [
      SizedBox(
        height: InspectCard.areaHeight,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '개인정보 처리방침 링크를 넣어 주세요.',
              style: AppText.of(14, color: AppColors.textBody),
            ),
            const SizedBox(height: AppSpacing.m),
            TextField(
              key: const ValueKey('inspect-link'),
              controller: _link,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              enableSuggestions: false,
              style: AppText.of(16),
              decoration: _inputDecoration('https://'),
              onChanged: (_) => setState(() => _linkError = null),
              onSubmitted: (value) {
                if (value.trim().isNotEmpty) _startLink();
              },
            ),
            // 안내가 나타나도 위아래가 밀리지 않게 자리를 남겨 둬요.
            SizedBox(
              height: 44,
              child: _linkError == null ? null : _ErrorText(_linkError!),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.l),
      AppPrimaryButton(
        label: '분석 시작',
        onPressed: _link.text.trim().isEmpty ? null : _startLink,
      ),
    ];
  }

  List<Widget> _textTab() {
    return [
      SizedBox(
        height: InspectCard.areaHeight,
        child: TextField(
          key: const ValueKey('inspect-text'),
          controller: _text,
          keyboardType: TextInputType.multiline,
          expands: true,
          maxLines: null,
          textAlignVertical: TextAlignVertical.top,
          style: AppText.of(15),
          decoration: _inputDecoration('약관이나 처리방침 내용을 붙여 넣어 주세요.'),
          onChanged: (_) => setState(() {}),
        ),
      ),
      const _Notice(InspectCard.pasteNotice),
      const SizedBox(height: AppSpacing.l),
      AppPrimaryButton(
        label: '분석 시작',
        onPressed: _text.text.trim().isEmpty
            ? null
            : () => _start(PastedTextInput(_text.text)),
      ),
    ];
  }

  InputDecoration _inputDecoration(String hint) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.m),
      borderSide: BorderSide(color: color),
    );
    return InputDecoration(
      hintText: hint,
      hintMaxLines: 3,
      hintStyle: AppText.of(15, color: AppColors.textCaption),
      contentPadding: const EdgeInsets.all(AppSpacing.l),
      enabledBorder: border(AppColors.dashedBorder),
      focusedBorder: border(AppColors.main),
    );
  }
}

/// 파일 첨부 / 링크 / 텍스트 (Figma `37:356`)
class _InputTabs extends StatelessWidget {
  const _InputTabs({required this.selected, required this.onSelect});

  final InspectTab selected;
  final ValueChanged<InspectTab> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.ml,
        vertical: AppSpacing.m,
      ),
      decoration: BoxDecoration(
        color: AppColors.tabTrack,
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      child: Row(
        children: [
          for (final tab in InspectTab.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: tab == selected,
                child: GestureDetector(
                  key: ValueKey('inspect-tab-${tab.name}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(tab),
                  child: Container(
                    height: 33,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: tab == selected ? AppColors.surface : null,
                      borderRadius: BorderRadius.circular(AppRadius.s),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        tab.label,
                        style: AppText.of(
                          16,
                          color: tab == selected
                              ? AppColors.tabTextOn
                              : AppColors.tabTextOff,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyUpload extends StatelessWidget {
  const _EmptyUpload({required this.onPick, required this.allowVideo});

  final VoidCallback? onPick;
  final bool allowVideo;

  @override
  Widget build(BuildContext context) {
    // 글자를 크게 설정해도 넘치지 않게 줄여서 보여줘요.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(HomeAssets.folderUpload),
          const SizedBox(height: AppSpacing.xl),
          FilledButton(
            onPressed: onPick,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.main,
              foregroundColor: AppColors.surface,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.ml),
              minimumSize: const Size(0, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.s),
              ),
            ),
            child: const Text(
              '업로드 파일 선택',
              style: TextStyle(
                fontFamily: AppText.fontFamily,
                fontSize: 16,
                fontWeight: AppText.medium,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          Text(
            allowVideo ? InspectCard.uploadHint : InspectCard.uploadHintWeb,
            style: AppText.of(
              12,
              weight: AppText.medium,
              color: AppColors.gray,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// 고른 파일. 캡처는 고른 순서에 번호를 붙여 보여줘요.
class _SelectedFiles extends StatelessWidget {
  const _SelectedFiles({
    required this.files,
    required this.onRemove,
    required this.onPickAgain,
  });

  final List<UploadFile> files;
  final ValueChanged<int> onRemove;
  final VoidCallback? onPickAgain;

  @override
  Widget build(BuildContext context) {
    final video = isVideoFile(files.first);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Column(
        children: [
          Text(
            video ? '영상 1개를 골랐어요' : '캡처 ${files.length}장을 골랐어요',
            style: AppText.of(15, weight: AppText.semiBold, height: 1.2),
          ),
          if (!video && files.length > 1)
            Text(
              '번호 순서대로 읽어요. 화면 위쪽이 1번이어야 해요.',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.of(12, color: AppColors.textBody),
            ),
          const SizedBox(height: AppSpacing.m),
          Expanded(
            child: video
                ? Center(
                    child: Text(
                      files.first.filename,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.of(14, color: AppColors.textBody),
                    ),
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: files.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: AppSpacing.m),
                    itemBuilder: (_, index) => _Thumbnail(
                      file: files[index],
                      number: index + 1,
                      onRemove: () => onRemove(index),
                    ),
                  ),
          ),
          TextButton(
            onPressed: onPickAgain,
            child: Text(
              '다시 고르기',
              style: AppText.of(
                14,
                weight: AppText.medium,
                color: AppColors.main,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({
    required this.file,
    required this.number,
    required this.onRemove,
  });

  final UploadFile file;
  final int number;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.s),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: AppColors.chip,
              child: Image.memory(
                file.bytes,
                fit: BoxFit.cover,
                cacheWidth: 216,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.image_outlined,
                  color: AppColors.iconPlaceholder,
                ),
              ),
            ),
            Positioned(
              left: AppSpacing.xs,
              top: AppSpacing.xs,
              child: Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.main,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$number',
                  textScaler: TextScaler.noScaling,
                  style: AppText.of(
                    12,
                    weight: AppText.bold,
                    color: AppColors.surface,
                    height: 1.2,
                  ),
                ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: IconButton(
                tooltip: '$number번 캡처 빼기',
                onPressed: onRemove,
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.barrier,
                  foregroundColor: AppColors.surface,
                ),
                iconSize: 16,
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.ml),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: AppText.of(12, color: AppColors.textBody),
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: AppText.of(12, color: AppColors.red),
        ),
      ),
    );
  }
}

/// 파일 첨부 영역의 점선 테두리
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter();

  static const double _dash = 4;
  static const double _gap = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.dashedBorder
      ..style = PaintingStyle.stroke;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.5),
          const Radius.circular(AppRadius.xl),
        ),
      );
    for (final metric in outline.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += _dash + _gap) {
        canvas.drawPath(metric.extractPath(start, start + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => false;
}
