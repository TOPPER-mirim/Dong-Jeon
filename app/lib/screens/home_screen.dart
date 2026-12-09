import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../api/analysis_service.dart';
import '../config.dart';
import '../data/analysis_history.dart';
import '../data/analyzed_lookup.dart';
import '../data/catalog.dart';
import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../widgets/app_primary_button.dart';
import 'analysis/analysis_screen.dart';
import 'analysis/result_screen.dart';
import 'dev/widget_preview_screen.dart';
import 'home/field_accordion.dart';
import 'home/floating_card.dart';
import 'home/home_assets.dart';
import 'home/home_section.dart';
import 'home/inspect_card.dart';
import 'home/media_picker.dart';
import 'home/privacy_principles.dart';
import 'home/reuse_sheet.dart';
import 'home/signal_guide.dart';

/// 홈 (Figma `20:180`)
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    this.createService = AnalysisService.fromConfig,
    this.pickMedia = pickMediaFromGallery,
    this.findAnalyzed = findAnalyzedInCatalog,
    this.saveRecord = saveAnalysisRecord,
  });

  /// 분석을 시작할 때마다 불러요. 테스트에서 바꿔 끼워요.
  final AnalysisService Function() createService;

  final PickMedia pickMedia;

  /// 이미 분석한 앱 찾기 (T37). 찾으면 Dify를 부르지 않고 저장된 결과를 고를 수 있어요.
  final Future<CatalogApp?> Function(AnalysisInput input) findAnalyzed;

  /// 저장된 결과를 열 때도 기록에 남겨요 (새로 분석했을 때와 같게).
  final SaveAnalysisRecord saveRecord;

  /// 디자인 프레임 폭. 넓은 화면(웹)에서는 이 폭으로 가운데에 놓아요.
  static const double _maxWidth = 402;

  /// 구역 사이 간격
  static const double _sectionGap = 40;

  Future<void> _start(BuildContext context, AnalysisInput input) async {
    final navigator = Navigator.of(context);
    final app = await findAnalyzed(input);
    if (app != null) {
      if (!context.mounted) return;
      final choice = await showReuseSheet(context, app);
      if (choice == null) return;
      if (choice == ReuseChoice.saved) {
        await saveRecord(app.result);
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => ResultScreen(result: app.result),
          ),
        );
        return;
      }
    }
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => AnalysisScreen(input: input, service: createService()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.homeBackground,
      // 스크롤해도 입력과 아코디언 상태가 남도록 목록을 한 번에 만들어요.
      child: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  AspectRatio(
                    aspectRatio: 402 / 226,
                    child: Image.asset(
                      HomeAssets.banner,
                      fit: BoxFit.cover,
                      semanticLabel: '그 앱, 내 정보를 얼마나 알고 있을까?',
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screen,
                      _sectionGap,
                      AppSpacing.screen,
                      _sectionGap,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HomeSection(
                          title: '초간단 이용약관 검사하기',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              InspectCard(
                                pickMedia: pickMedia,
                                onStart: (input) => _start(context, input),
                              ),
                              // Android 앱에서만 보여요 (T26). 안 보일 때는 자리도 차지하지 않아요.
                              const FloatingCard(),
                            ],
                          ),
                        ),
                        const SizedBox(height: _sectionGap),
                        HomeSection(
                          title: '동전의 신호등은 이렇게 정해요',
                          leading: SvgPicture.asset(HomeAssets.signalDots),
                          child: const SignalGuideCards(),
                        ),
                        const SizedBox(height: _sectionGap),
                        const HomeSection(
                          title: '내 정보는 이렇게 다뤄져요',
                          child: PrivacyPrinciples(),
                        ),
                        const SizedBox(height: _sectionGap),
                        const HomeSection(
                          title: '동전은 아래 10가지를 확인해요',
                          child: FieldAccordionList(),
                        ),
                        // 개발용 버튼은 설정하지 않으면 릴리스 빌드에 나타나지 않아요.
                        if (kDebugMode || AppConfig.showPreview) ...[
                          const SizedBox(height: _sectionGap),
                          AppPrimaryButton(
                            label: '공통 위젯 미리보기 (개발용)',
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const WidgetPreviewScreen(),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
