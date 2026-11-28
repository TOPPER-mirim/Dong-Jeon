import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../theme/risk_level.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_filter_button.dart';
import '../../widgets/app_filter_chip.dart';
import '../../widgets/app_gnb.dart';
import '../../widgets/app_list_row.dart';
import '../../widgets/app_primary_button.dart';
import '../../widgets/app_search_field.dart';
import '../../widgets/app_segmented_tabs.dart';
import '../../widgets/app_toggle.dart';
import '../../widgets/dongjeon_character.dart';
import '../../widgets/signal_row.dart';

/// 개발용: 공통 위젯을 한 화면에 모아 Figma와 비교해요.
class WidgetPreviewScreen extends StatefulWidget {
  const WidgetPreviewScreen({super.key});

  @override
  State<WidgetPreviewScreen> createState() => _WidgetPreviewScreenState();
}

class _WidgetPreviewScreenState extends State<WidgetPreviewScreen> {
  static const _chips = ['전체', '보통', '주의', '위험'];

  int _chip = 0;
  int _tab = 0;
  bool _toggle = false;
  bool _filtered = false;
  AppTab _gnb = AppTab.home;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('공통 위젯 미리보기')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.screen),
        children: [
          _title('GNB 14:1877'),
          MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: AppGnb(
              current: _gnb,
              onSelect: (tab) => setState(() => _gnb = tab),
            ),
          ),
          _title('신호등 캐릭터 14:269'),
          const SizedBox(
            height: 150,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                DongjeonCharacter(RiskLevel.normal, size: 80),
                DongjeonCharacter(RiskLevel.caution, size: 80),
                DongjeonCharacter(RiskLevel.danger, size: 80),
                DongjeonCharacter(RiskLevel.unknown, size: 40),
              ],
            ),
          ),
          _title('필터 칩 28:566'),
          Wrap(
            spacing: AppSpacing.s,
            children: [
              for (final (index, label) in _chips.indexed)
                AppFilterChip(
                  label: label,
                  selected: _chip == index,
                  onTap: () => setState(() => _chip = index),
                ),
            ],
          ),
          _title('필터 버튼 43:1829 (누르면 선택 상태 전환)'),
          Align(
            alignment: Alignment.centerLeft,
            child: AppFilterButton(
              selected: _filtered,
              onTap: () => setState(() => _filtered = !_filtered),
            ),
          ),
          _title('결과 탭 53:4152'),
          AppSegmentedTabs(
            labels: const ['요약', '이건 꺼도 돼요', '동종 앱 비교'],
            selectedIndex: _tab,
            onSelect: (index) => setState(() => _tab = index),
          ),
          _title('토글 47:1405'),
          Align(
            alignment: Alignment.centerLeft,
            child: AppToggle(
              value: _toggle,
              onChanged: (value) => setState(() => _toggle = value),
            ),
          ),
          _title('기본 버튼 43:3133 / 바텀시트 43:2871'),
          AppPrimaryButton(label: '바텀시트 열기', onPressed: _openSheet),
          _title('검색창 30:838'),
          const AppSearchField(),
          _title('앱 목록 행: 둘러보기 30:763'),
          for (final level in const [
            RiskLevel.normal,
            RiskLevel.caution,
            RiskLevel.danger,
          ])
            AppListRow(
              appName: '앱 이름',
              level: level,
              caption: '쇼핑 · 2026.00.00 기준',
              onTap: () {},
            ),
          _title('앱 목록 행: 기록 43:704'),
          AppListRow(
            appName: '이름이 아주 길어서 한 줄을 넘는 앱은 말줄임표로 보여요',
            level: RiskLevel.caution,
            caption: '쇼핑 · 오후 8:34',
            showArrow: true,
            onTap: () {},
          ),
          _title('항목별 신호등 행 53:4257'),
          for (final level in RiskLevel.values)
            SignalRow(
              level: level,
              fieldLabel: 'text',
              title: 'Text',
              onTap: () {},
            ),
        ],
      ),
    );
  }

  Widget _title(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxl, bottom: AppSpacing.m),
      child: Text(text, style: AppText.of(12, color: AppColors.textCaption)),
    );
  }

  void _openSheet() {
    showAppBottomSheet<void>(
      context,
      builder: (context) => Column(
        children: [
          const DongjeonCharacter(RiskLevel.danger, size: 115),
          const SizedBox(height: AppSpacing.m),
          Text(
            RiskLevel.danger.label,
            style: AppText.title(20, color: AppColors.red),
          ),
          const SizedBox(height: AppSpacing.xxxl),
          AppPrimaryButton(
            label: '확인',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
