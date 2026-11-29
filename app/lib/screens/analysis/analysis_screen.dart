import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/analysis_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_primary_button.dart';
import 'result_screen.dart';

/// 분석하는 동안 보여주는 **임시** 화면. 로딩 디자인(Figma `20:202`)은 T20에서 만들어요.
///
/// 화면을 나가면 분석 요청도 끊어요.
class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key, required this.input, required this.service});

  final AnalysisInput input;
  final AnalysisService service;

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  StreamSubscription<AnalysisEvent>? _subscription;
  AnalysisStage _stage = AnalysisStage.reading;
  AnalysisError? _error;

  @override
  void initState() {
    super.initState();
    _subscription = widget.service.analyze(widget.input).listen(_onEvent);
  }

  void _onEvent(AnalysisEvent event) {
    if (!mounted) return;
    switch (event) {
      case AnalysisProgress(:final stage):
        setState(() => _stage = stage);
      case AnalysisCompleted(:final result):
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => ResultScreen(result: result)),
        );
      case AnalysisFailed(:final error):
        setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      appBar: AppBar(backgroundColor: AppColors.background),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.screen),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (error == null) ...[
                  const CircularProgressIndicator(),
                  const SizedBox(height: AppSpacing.xxl),
                  Text(
                    '${_stage.number}/${AnalysisStage.values.length}',
                    style: AppText.of(14, color: AppColors.textMuted),
                  ),
                ],
                const SizedBox(height: AppSpacing.m),
                Text(
                  error?.message ?? _stage.message,
                  textAlign: TextAlign.center,
                  style: AppText.of(18, weight: AppText.semiBold),
                ),
                if (error != null) ...[
                  const SizedBox(height: AppSpacing.xxl),
                  AppPrimaryButton(
                    label: '돌아가기',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
