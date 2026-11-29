import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../api/analysis_service.dart';
import '../../data/analysis_history.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_primary_button.dart';
import 'analysis_assets.dart';
import 'loading_step.dart';
import 'result_screen.dart';

/// 분석 로딩 (Figma `20:202`). 진행 이벤트에 맞춰 4단계의 체크가 하나씩 켜지고,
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
  });

  final AnalysisInput input;
  final AnalysisService service;
  final SaveAnalysisRecord saveRecord;

  /// 이 시간이 지나도 끝나지 않으면 오래 걸린다고 알려요.
  static const slowAfter = Duration(seconds: 20);

  /// 체크 4개가 모두 켜진 것을 보여주고 결과로 넘어가기까지의 시간
  static const doneHold = Duration(milliseconds: 1100);

  static const title = '동전이 확인하고 있어요...';
  static const errorTitle = '분석하지 못했어요';
  static const slowNotice = '조금 오래 걸리고 있어요.\n화면을 닫지 말고 기다려 주세요.';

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
        unawaited(_save(result));
        _doneTimer = Timer(AnalysisScreen.doneHold, () => _showResult(result));
      case AnalysisFailed(:final error):
        _slowTimer?.cancel();
        setState(() => _error = error);
    }
  }

  /// 기록을 남기지 못해도 결과는 보여줘요.
  Future<void> _save(AnalysisResult result) async {
    try {
      await widget.saveRecord(result);
    } catch (e, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          // 예외 문자열에는 결과 내용이 섞일 수 있어서 종류만 남겨요.
          exception: StateError('기록 저장 실패: ${e.runtimeType}'),
          stack: stack,
        ),
      );
    }
  }

  void _showResult(AnalysisResult result) {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    // 나가는 중이면 결과 화면을 띄우지 않아요.
    if (route == null || !route.isActive) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => ResultScreen(result: result)),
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
              children: error == null
                  ? _loadingContent()
                  : _errorContent(error),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _loadingContent() {
    return [
      const Spacer(flex: 171),
      const _Face(),
      const SizedBox(height: 55),
      const _Title(AnalysisScreen.title),
      const SizedBox(height: 29),
      const _Spinner(),
      // 안내가 나타나도 아래 단계가 밀리지 않게 자리를 남겨 둬요.
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 80),
        child: Center(
          child: _slow && !_completed
              ? Semantics(
                  liveRegion: true,
                  child: Text(
                    AnalysisScreen.slowNotice,
                    textAlign: TextAlign.center,
                    style: AppText.of(14, color: AppColors.surface),
                  ),
                )
              : null,
        ),
      ),
      for (final stage in AnalysisStage.values) ...[
        if (stage.number > 1) const SizedBox(height: AppSpacing.ml),
        LoadingStep(
          key: ValueKey('loading-step-${stage.number}'),
          message: stage.message,
          done: _completed || stage.number < _stage.number,
          current: !_completed && stage == _stage,
        ),
      ],
      const Spacer(flex: 37),
    ];
  }

  /// 에러 화면은 디자인에 없어서 로딩 화면의 배경과 캐릭터를 그대로 써요.
  List<Widget> _errorContent(AnalysisError error) {
    // 다시 해도 결과가 같은 실패에는 "다시 시도"를 보여주지 않아요.
    final canRetry =
        error.kind != AnalysisFailureKind.unsupportedVersion &&
        error.kind != AnalysisFailureKind.config;
    return [
      const Spacer(flex: 171),
      const _Face(),
      const SizedBox(height: 55),
      const _Title(AnalysisScreen.errorTitle),
      const Spacer(flex: 133),
      Container(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        child: Column(
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                // 단어 중간에서 줄이 바뀌지 않게 문장마다 나눠요.
                error.message.replaceAll('. ', '.\n'),
                textAlign: TextAlign.center,
                style: AppText.of(
                  18,
                  weight: AppText.medium,
                  color: AppColors.inputTitle,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            if (canRetry) ...[
              AppPrimaryButton(
                label: '다시 시도',
                onPressed: () => setState(_start),
              ),
              const SizedBox(height: AppSpacing.m),
            ],
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(
                '돌아가기',
                style: AppText.of(
                  16,
                  weight: AppText.semiBold,
                  color: AppColors.textBody,
                ),
              ),
            ),
          ],
        ),
      ),
      const Spacer(flex: 37),
    ];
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
  const _SpreadColumn({required this.children});

  final List<Widget> children;

  /// 디자인 폭 402에서 좌우 여백 20을 뺀 폭
  static const double _maxWidth = 362;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: IntrinsicHeight(
            child: Center(
              child: Container(
                constraints: const BoxConstraints(
                  maxWidth: _maxWidth + AppSpacing.screen * 2,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screen,
                  vertical: AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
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

class _Spinner extends StatefulWidget {
  const _Spinner();

  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turns = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: RotationTransition(
        turns: _turns,
        child: SvgPicture.asset(AnalysisAssets.spinner),
      ),
    );
  }
}
