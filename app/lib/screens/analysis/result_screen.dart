import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../api/analysis_service.dart';
import '../../data/catalog.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/app_segmented_tabs.dart';
import '../main_shell.dart';
import 'can_off_tab.dart';
import 'compare_tab.dart';
import 'summary_tab.dart';

/// 분석 결과 화면 (Figma `49:3306`): 상단 바 + 탭 3개.
class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.result,
    this.loadAverages = loadCategoryAverages,
  });

  static const title = '분석 결과';
  static const tabs = ['요약', '이건 꺼도 돼요', '동종 앱 비교'];

  /// "이건 꺼도 돼요" 탭의 순서
  static const canOffTab = 1;

  final AnalysisResult result;

  /// 비교 탭의 카테고리 평균을 읽는 함수
  final Future<Map<AppCategory, CategoryAverage>> Function() loadAverages;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  int _tab = 0;

  /// "이건 꺼도 돼요"에서 고른 항목. 화면을 닫으면 사라지고, 저장도 전송도 하지 않아요.
  Set<String> _agreedIds = const {};

  /// 비교 탭을 처음 열 때 한 번만 읽어요.
  late final Future<Map<AppCategory, CategoryAverage>> _averages = widget
      .loadAverages();

  /// 비교 탭에서 직접 고른 종류. 결과의 카테고리는 바꾸지 않고, 화면을 닫으면 사라져요.
  AppCategory? _compareCategory;

  /// 근거 시트의 "꺼도 되는 항목 확인하기"로 꺼도 돼요 탭에 왔을 때 그 카드의 항목
  String? _focusField;

  void _select(int index) => setState(() {
    _tab = index;
    _focusField = null;
  });

  void _showOptional(String? field) => setState(() {
    _tab = ResultScreen.canOffTab;
    _focusField = field;
  });

  /// 결과 화면을 닫고, 둘러보기 탭을 그 카테고리로 열어요. null이면 전체예요.
  void _explore(AppCategory? category) =>
      openExplore(context, category: category);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const _ResultHeader(),
          const SizedBox(height: AppSpacing.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: AppSegmentedTabs(
              labels: ResultScreen.tabs,
              selectedIndex: _tab,
              onSelect: _select,
            ),
          ),
          Expanded(
            child: switch (_tab) {
              0 => SummaryTab(
                result: widget.result,
                onShowOptionalItems: _showOptional,
              ),
              ResultScreen.canOffTab => CanOffTab(
                result: widget.result,
                agreedIds: _agreedIds,
                onChanged: (ids) => setState(() => _agreedIds = ids),
                onShowSummary: () => _select(0),
                focusField: _focusField,
              ),
              _ => CompareTab(
                result: widget.result,
                averages: _averages,
                category: _compareCategory ?? widget.result.category,
                onPickCategory: (category) =>
                    setState(() => _compareCategory = category),
                onExplore: _explore,
                onShowSummary: () => _select(0),
              ),
            },
          ),
          _Disclaimer(widget.result.disclaimer),
        ],
      ),
    );
  }
}

/// 상단 바: 뒤로가기 + "분석 결과"
class _ResultHeader extends StatelessWidget {
  const _ResultHeader();

  static const double _designHeight = 117;
  static const double _hitSize = 48;

  /// 디자인의 제목 아래 여백 20에서, 터치 영역(48)이 제목(30)보다 큰 만큼 빼요.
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
            blurRadius: 10,
          ),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        height: _hitSize,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 64),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Semantics(
                  header: true,
                  child: Text(
                    ResultScreen.title,
                    style: AppText.of(
                      20,
                      weight: AppText.semiBold,
                      color: AppColors.main,
                    ),
                  ),
                ),
              ),
            ),
            // 아이콘(24)의 왼쪽 위치는 25. 터치 영역을 48로 넓혀요.
            Positioned(
              left: 13,
              child: IconButton(
                tooltip: '뒤로가기',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: _hitSize,
                  height: _hitSize,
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
    );
  }
}

/// 법률 자문이 아니라는 안내. 디자인에는 없어서 모든 탭의 아래에 고정해요.
class _Disclaimer extends StatelessWidget {
  const _Disclaimer(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.dividerStrong)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screen,
            vertical: AppSpacing.ml,
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: AppText.of(12, color: AppColors.textBody),
          ),
        ),
      ),
    );
  }
}
