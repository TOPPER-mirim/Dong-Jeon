import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../api/analysis_input.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_primary_button.dart';
import '../../widgets/dashed_border.dart';
import 'home_assets.dart';
import 'input_validation.dart';
import 'inspect_request.dart';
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
  static const captureNotice = '캡처에 이름·전화번호가 보이면 가린 뒤 올려 주세요.';

  static const startLabel = '검사 시작';
  static String fileStartLabel(int n) => '파일 $n개 $startLabel';
  static const addMoreLabel = '+ 파일 더 추가하기';
  static const linkLabel = '개인정보 처리방침 링크';
  static const pasteLabel = '붙여넣기';
  static const linkHint = "앱 설정 › 약관 및 정책에서 '개인정보 처리방침' 링크를\n복사할 수 있어요.";
  static const legalNote = '동전의 분석은 법률 자문이 아니에요.';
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
  void initState() {
    super.initState();
    inspectRequests.addListener(_onInspectRequest);
  }

  /// 분석 실패 화면에서 "다른 파일 올리기"·"링크로 넣기"를 눌렀을 때
  void _onInspectRequest() {
    final request = inspectRequests.value;
    if (request == null) return;
    setState(() {
      _tab = request.tab;
      // 읽지 못한 파일이 그대로 남아 있지 않게 비워요.
      if (request.tab == InspectTab.file) {
        _files = const [];
        _fileError = null;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignment: 0.5);
    });
  }

  @override
  void dispose() {
    inspectRequests.removeListener(_onInspectRequest);
    _link.dispose();
    _text.dispose();
    super.dispose();
  }

  void _select(InspectTab tab) {
    FocusScope.of(context).unfocus();
    setState(() => _tab = tab);
  }

  /// 갤러리에서 골라 지금 목록 뒤에 붙여요.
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
      _fileError = error;
      // 고르지 않고 닫으면 이전 상태를 그대로 둬요.
      if (picked != null && picked.isNotEmpty) _files = [..._files, ...picked];
    });
  }

  void _removeFile(int index) {
    setState(() {
      _files = [..._files]..removeAt(index);
      _fileError = null;
    });
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (!mounted || text == null || text.isEmpty) return;
    setState(() {
      _link.text = text;
      _linkError = null;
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

  /// 아래 "검사 시작" 버튼. 누를 수 없으면 null.
  (String, VoidCallback?) _startButton() {
    switch (_tab) {
      case InspectTab.file:
        final valid = validFiles(_files, allowVideo: widget.allowVideo);
        return (
          valid.isEmpty
              ? InspectCard.startLabel
              : InspectCard.fileStartLabel(valid.length),
          valid.isEmpty || _picking ? null : () => _start(toFileInput(valid)),
        );
      case InspectTab.link:
        return (
          InspectCard.startLabel,
          _link.text.trim().isEmpty ? null : _startLink,
        );
      case InspectTab.text:
        return (
          InspectCard.startLabel,
          _text.text.trim().isEmpty
              ? null
              : () => _start(PastedTextInput(_text.text)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final (startLabel, onStart) = _startButton();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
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
        ),
        const SizedBox(height: AppSpacing.screen),
        AppPrimaryButton(label: startLabel, onPressed: onStart),
        const SizedBox(height: AppSpacing.l),
        Text(
          InspectCard.legalNote,
          textAlign: TextAlign.center,
          style: AppText.of(13, color: AppColors.textMuted),
        ),
      ],
    );
  }

  List<Widget> _fileTab() {
    if (_files.isEmpty) {
      return [
        CustomPaint(
          foregroundPainter: const DashedBorderPainter(
            color: AppColors.dashedBorder,
            radius: AppRadius.xl,
          ),
          child: SizedBox(
            height: InspectCard.areaHeight,
            child: _EmptyUpload(
              onPick: _picking ? null : _pick,
              allowVideo: widget.allowVideo,
            ),
          ),
        ),
        if (_fileError != null) _ErrorText(_fileError!),
        const _Notice(InspectCard.captureNotice),
      ];
    }
    final problems = fileProblems(_files, allowVideo: widget.allowVideo);
    return [
      for (final (i, file) in _files.indexed)
        _FileRow(
          key: ValueKey('file-$i'),
          file: file,
          problem: problems[i],
          last: i == _files.length - 1,
          onRemove: () => _removeFile(i),
        ),
      const SizedBox(height: AppSpacing.xl),
      _AddMoreButton(onPressed: _picking ? null : _pick),
      if (_fileError != null) _ErrorText(_fileError!),
      const _Notice(InspectCard.captureNotice),
    ];
  }

  List<Widget> _linkTab() {
    return [
      Text(
        InspectCard.linkLabel,
        style: AppText.of(16, weight: AppText.semiBold, height: 1.2),
      ),
      const SizedBox(height: AppSpacing.m),
      Row(
        children: [
          Expanded(
            child: TextField(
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
          ),
          const SizedBox(width: AppSpacing.m),
          SizedBox(
            height: 50,
            child: TextButton(
              onPressed: _paste,
              style: TextButton.styleFrom(
                backgroundColor: AppColors.sectionTint,
                foregroundColor: AppColors.main,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.m),
                ),
              ),
              child: Text(
                InspectCard.pasteLabel,
                style: AppText.of(
                  15,
                  weight: AppText.semiBold,
                  color: AppColors.main,
                  height: 1.2,
                ),
              ),
            ),
          ),
        ],
      ),
      if (_linkError != null) _ErrorText(_linkError!),
      const SizedBox(height: AppSpacing.m),
      Text(
        InspectCard.linkHint,
        style: AppText.of(13, color: AppColors.textBody, height: 1.4),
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

/// 고른 파일 한 줄 (Figma `272:13418`). 문제가 있으면 빨간 안내를 보여주고 검사에서 빼요.
class _FileRow extends StatelessWidget {
  const _FileRow({
    super.key,
    required this.file,
    required this.problem,
    required this.last,
    required this.onRemove,
  });

  final UploadFile file;
  final String? problem;
  final bool last;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final video = isVideoFile(file);
    final problem = this.problem;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: problem == null ? AppColors.chip : AppColors.badgeMore,
              borderRadius: BorderRadius.circular(AppRadius.ml),
            ),
            child: Icon(
              problem != null
                  ? Icons.error
                  : video
                  ? Icons.play_arrow_rounded
                  : Icons.image_outlined,
              size: problem == null ? 22 : 24,
              color: problem == null
                  ? AppColors.iconPlaceholder
                  : AppColors.red,
            ),
          ),
          const SizedBox(width: AppSpacing.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.filename,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.of(16, weight: AppText.bold, height: 1.3),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Semantics(
                  liveRegion: problem != null,
                  child: Text(
                    problem ??
                        '${video ? '영상' : '이미지'} · ${fileSizeLabel(file.bytes.length)}',
                    style: AppText.of(
                      13,
                      color: problem == null
                          ? AppColors.textMuted
                          : AppColors.red,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '${file.filename} 빼기',
            onPressed: onRemove,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// "+ 파일 더 추가하기" (점선 테두리)
class _AddMoreButton extends StatelessWidget {
  const _AddMoreButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: const DashedBorderPainter(
        color: AppColors.dashedBorder,
        radius: AppRadius.m,
      ),
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.m),
          ),
        ),
        child: Text(
          InspectCard.addMoreLabel,
          style: AppText.of(15, weight: AppText.semiBold, height: 1.2),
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
