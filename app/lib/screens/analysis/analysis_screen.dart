import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../api/analysis_service.dart';
import '../../data/analysis_history.dart';
import '../../floating/floating_button.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../theme/risk_level.dart';
import '../../widgets/dongjeon_character.dart';
import '../home/inspect_request.dart';
import 'analysis_assets.dart';
import 'failure_guide.dart';
import 'loading_spinner.dart';
import 'loading_step.dart';
import 'result_screen.dart';

/// 분석 로딩 (Figma `270:3155`). 진행 이벤트에 맞춰 4단계의 체크가 하나씩 켜지고,
/// 끝나면 기록을 남기고 결과 화면으로 바꿔요.
///
/// 홈 입력과 플로팅 캡처·녹화(T30)가 같이 써요. 입력을 가지고 이 화면을 열면
/// 분석이 시작되고, 화면을 나가면 분석 요청도 끊어요.
class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({
    super.key,
    required this.input,
    required this.service,
    this.saveRecord = saveAnalysisRecord,
    this.renameRecord = renameAnalysisRecord,
    this.notice,
  });

  final AnalysisInput input;
  final AnalysisService service;
  final SaveAnalysisRecord saveRecord;
  final RenameAnalysisRecord renameRecord;

  /// 결과 화면 위에 띄울 안내 ([ResultScreen.notice])
  final String? notice;

  /// 이 시간이 지나도 끝나지 않으면 오래 걸린다고 알려요.
  static const slowAfter = Duration(seconds: 20);

  /// 체크 4개가 모두 켜진 것을 보여주고 결과로 넘어가기까지의 시간
  static const doneHold = Duration(milliseconds: 1100);

  static const title = '동전이 확인하고 있어요...';
  static const slowTitle = '약관이 길어서 조금 더 걸리고 있어요';
  static const slowBody = '화면을 닫지 말고 잠시만 기다려 주세요.';
  static const cancelLabel = '분석 취소하고 돌아가기';

  static String countLabel(AnalysisStage stage) =>
      '${AnalysisStage.values.length}단계 중 ${stage.number}단계';

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  StreamSubscription<AnalysisEvent>? _subscription;
  Timer? _slowTimer;
  Timer? _doneTimer;

  AnalysisStage _stage = AnalysisStage.reading;
  AnalysisError? _error;
  bool _completed = false;
  bool _slow = false;

  /// 결과를 남긴 기록의 id. 결과 화면에서 이름을 넣으면 이 기록을 고쳐요.
  Future<String?> _saved = Future.value();

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _subscription?.cancel();
    _slowTimer?.cancel();
    _stage = AnalysisStage.reading;
    _error = null;
    _slow = false;
    _slowTimer = Timer(
      AnalysisScreen.slowAfter,
      () => setState(() => _slow = true),
    );
    _subscription = widget.service.analyze(widget.input).listen(_onEvent);
  }

  void _onEvent(AnalysisEvent event) {
    if (!mounted || _completed) return;
    switch (event) {
      case AnalysisProgress(:final stage):
        setState(() => _stage = stage);
      case AnalysisCompleted(:final result):
        _slowTimer?.cancel();
        setState(() => _completed = true);
        _saved = _save(result);
        _doneTimer = Timer(AnalysisScreen.doneHold, () => _showResult(result));
      case AnalysisFailed(:final error):
        _slowTimer?.cancel();
        setState(() => _error = error);
    }
  }

  /// 기록을 남기지 못해도 결과는 보여줘요. 남긴 기록의 id를 돌려줘요.
  Future<String?> _save(AnalysisResult result) async {
    try {
      return await widget.saveRecord(result);
    } catch (e, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          // 예외 문자열에는 결과 내용이 섞일 수 있어서 종류만 남겨요.
          exception: StateError('기록 저장 실패: ${e.runtimeType}'),
          stack: stack,
        ),
      );
      return null;
    }
  }

  void _showResult(AnalysisResult result) {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    // 나가는 중이면 결과 화면을 띄우지 않아요.
    if (route == null || !route.isActive) return;
    final saved = _saved;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(
          result: result,
          notice: widget.notice,
          onRename: (name, category) async {
            final id = await saved;
            if (id != null) await widget.renameRecord(id, name, category);
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _slowTimer?.cancel();
    _doneTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.main,
        body: _LoadingBackground(
          child: SafeArea(
            child: _SpreadColumn(
              builder: (compact) => error == null
                  ? _loadingContent(compact)
                  : _errorContent(error, compact),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _loadingContent(bool compact) {
    final slow = _slow && !_completed;
    return [
      const Spacer(flex: 100),
      const _Face(),
      SizedBox(height: compact ? 28 : 55),
      const _Title(AnalysisScreen.title),
      const SizedBox(height: AppSpacing.xl),
      Text(
        AnalysisScreen.countLabel(
          _completed ? AnalysisStage.values.last : _stage,
        ),
        textAlign: TextAlign.center,
        style: AppText.of(15, color: AppColors.loadingCount, height: 1.2),
      ),
      SizedBox(height: compact ? 14 : 33),
      // 스피너가 안내 카드로 바뀌어도 아래 단계가 밀리지 않게 카드만큼 자리를 둬요.
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 70),
        child: slow
            ? const _SlowNotice()
            : const Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: EdgeInsets.only(top: 3),
                  child: LoadingSpinner(AnalysisAssets.spinner),
                ),
              ),
      ),
      SizedBox(height: compact ? AppSpacing.l : 22),
      for (final stage in AnalysisStage.values) ...[
        if (stage.number > 1) const SizedBox(height: AppSpacing.ml),
        LoadingStep(
          key: ValueKey('loading-step-${stage.number}'),
          message: stage.message,
          done: _completed || stage.number < _stage.number,
          current: !_completed && stage == _stage,
        ),
      ],
      Visibility(
        visible: slow,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
          child: Text(
            AnalysisScreen.cancelLabel,
            textAlign: TextAlign.center,
            style:
                AppText.of(
                  15,
                  weight: AppText.semiBold,
                  color: AppColors.surface,
                  height: 1.2,
                ).copyWith(
                  decoration: TextDecoration.underline,
                  decorationColor: AppColors.surface,
                ),
          ),
        ),
      ),
      const Spacer(flex: 3),
    ];
  }

  /// 실패 화면 (Figma `269:6688`). 이유마다 다른 안내는 [FailureGuide]가 정해요.
  List<Widget> _errorContent(AnalysisError error, bool compact) {
    final guide = FailureGuide.of(
      error,
      canRecord: FloatingButton.instance.isSupported,
    );
    return [
      const Spacer(flex: 120),
      const ExcludeSemantics(
        child: Center(child: DongjeonCharacter(RiskLevel.unknown, size: 113)),
      ),
      SizedBox(height: compact ? 28 : 55),
      _Title(guide.title),
      const SizedBox(height: AppSpacing.xl),
      Semantics(
        liveRegion: true,
        child: Text(
          // 단어 중간에서 줄이 바뀌지 않게 문장마다 나눠요.
          guide.body.replaceAll('. ', '.\n'),
          textAlign: TextAlign.center,
          style: AppText.of(16, color: AppColors.surface, height: 25 / 16),
        ),
      ),
      if (guide.tips.isNotEmpty) ...[
        SizedBox(height: compact ? AppSpacing.xxl : 44),
        _TipsCard(guide.tips),
      ],
      const Spacer(flex: 94),
      const SizedBox(height: AppSpacing.xxl),
      for (final (index, action) in guide.actions.indexed) ...[
        if (index > 0) const SizedBox(height: AppSpacing.ml),
        _FailureButton(
          action.label,
          filled: index == 0,
          onPressed: () => _onFailureAction(action),
        ),
      ],
      const Spacer(flex: 24),
    ];
  }

  void _onFailureAction(FailureAction action) {
    switch (action) {
      case FailureAction.retry:
        setState(_start);
      case FailureAction.back:
        Navigator.of(context).pop();
      case FailureAction.file || FailureAction.link || FailureAction.text:
        openInspect(context, action.tab!);
    }
  }
}

/// 파란 바탕 + 아래에서 올라오는 빛
class _LoadingBackground extends StatelessWidget {
  const _LoadingBackground({required this.child});

  final Widget child;

  /// 디자인(402×874)에서 빛 원의 지름, 중심의 가로 어긋남, 화면 아래로 나간 길이
  static const double _glowSize = 1227.72;
  static const double _glowShiftX = -5.04;
  static const double _glowBelow = 681.73;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: (constraints.maxWidth - _glowSize) / 2 + _glowShiftX,
            bottom: -_glowBelow,
            width: _glowSize,
            height: _glowSize,
            child: SvgPicture.asset(AnalysisAssets.backgroundGlow),
          ),
          child,
        ],
      ),
    );
  }
}

/// 화면이 크면 디자인 비율로 위아래 여백을 나누고, 작으면 스크롤해요.
class _SpreadColumn extends StatelessWidget {
  const _SpreadColumn({required this.builder});

  /// 화면이 낮으면 true를 넘겨서 빈 자리를 줄이게 해요.
  final List<Widget> Function(bool compact) builder;

  /// 상태 바를 뺀 높이가 이보다 낮으면 디자인 간격으로는 한 화면에 들어가지 않아요.
  static const double _compactBelow = 740;

  /// 디자인 폭 402에서 좌우 여백 20을 뺀 폭
  static const double _maxWidth = 362;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: Center(
          // 폭을 먼저 정해야 글이 꺾인 높이까지 맞게 재요.
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: _maxWidth + AppSpacing.screen * 2,
              minHeight: constraints.maxHeight,
            ),
            child: IntrinsicHeight(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screen,
                  vertical: AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: builder(constraints.maxHeight < _compactBelow),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Face extends StatelessWidget {
  const _Face();

  /// 동그라미 지름. 레이아웃은 이만큼만 차지해요.
  static const double _size = 114;

  /// 빛까지 포함한 이미지 한 변
  static const double _glowSize = 313.961;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox.square(
        dimension: _size,
        child: OverflowBox(
          maxWidth: _glowSize,
          maxHeight: _glowSize,
          child: Image.asset(
            AnalysisAssets.face,
            width: _glowSize,
            height: _glowSize,
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      // 좁은 화면이나 큰 글자에서도 한 줄로 보여줘요.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, style: AppText.title(24, color: AppColors.surface)),
      ),
    );
  }
}

/// 20초가 지나면 스피너 자리에 나타나는 안내 카드 (Figma `270:3256`)
class _SlowNotice extends StatelessWidget {
  const _SlowNotice();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 14, AppSpacing.l, 14),
        decoration: BoxDecoration(
          color: AppColors.loadingNotice,
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: SvgPicture.asset(AnalysisAssets.info),
            ),
            const SizedBox(width: AppSpacing.ml),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AnalysisScreen.slowTitle,
                    style: AppText.of(16, weight: AppText.bold, height: 1.4),
                  ),
                  Text(
                    AnalysisScreen.slowBody,
                    style: AppText.of(
                      14,
                      color: AppColors.textDesc,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "이렇게 해 보세요" 카드
class _TipsCard extends StatelessWidget {
  const _TipsCard(this.tips);

  final List<String> tips;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screen,
        vertical: 18,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '이렇게 해 보세요',
            style: AppText.of(16, weight: AppText.bold, height: 1.2),
          ),
          const SizedBox(height: AppSpacing.s),
          for (final tip in tips)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.m),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(top: 8),
                    decoration: const BoxDecoration(
                      color: AppColors.main,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.ml),
                  Expanded(
                    child: Text(
                      tip,
                      style: AppText.of(
                        15,
                        color: AppColors.textDesc,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 파란 바탕 위의 버튼. [filled]면 흰 버튼, 아니면 흰 테두리 버튼
class _FailureButton extends StatelessWidget {
  const _FailureButton(
    this.label, {
    required this.filled,
    required this.onPressed,
  });

  final String label;
  final bool filled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final color = filled ? AppColors.main : AppColors.surface;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: filled ? AppColors.surface : null,
        foregroundColor: color,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          side: filled
              ? BorderSide.none
              : const BorderSide(color: AppColors.surface, width: 1.5),
        ),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: AppText.of(17, weight: AppText.bold, color: color),
      ),
    );
  }
}
