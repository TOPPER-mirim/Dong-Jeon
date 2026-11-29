import 'package:flutter/material.dart';

import '../../api/analysis_result.dart';
import '../../data/history_filter.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../theme/risk_level.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_filter_chip.dart';
import '../../widgets/app_primary_button.dart';

/// 기록 필터 시트를 열고, "적용하기"를 누르면 고른 필터를 돌려줘요. 닫으면 null.
Future<HistoryFilter?> showHistoryFilterSheet(
  BuildContext context,
  HistoryFilter current,
) {
  return showAppBottomSheet<HistoryFilter>(
    context,
    builder: (_) => HistoryFilterSheet(initial: current),
  );
}

/// 필터 시트 (Figma `43:1324`): 위험도 등급 / 기간 / 카테고리 + 적용하기
class HistoryFilterSheet extends StatefulWidget {
  const HistoryFilterSheet({super.key, required this.initial});

  final HistoryFilter initial;

  static const apply = '적용하기';

  @override
  State<HistoryFilterSheet> createState() => _HistoryFilterSheetState();
}

class _HistoryFilterSheetState extends State<HistoryFilterSheet> {
  late HistoryFilter _filter = widget.initial;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Section<RiskLevel?>(
          title: '위험도 등급',
          options: const [
            null,
            RiskLevel.normal,
            RiskLevel.caution,
            RiskLevel.danger,
          ],
          label: (v) => v?.label ?? '전체',
          selected: _filter.level,
          keyPrefix: 'sheet-level',
          onSelect: (v) =>
              setState(() => _filter = _filter.copyWith(level: () => v)),
        ),
        const SizedBox(height: AppSpacing.xl + AppSpacing.xs),
        _Section<HistoryPeriod>(
          title: '기간',
          options: HistoryPeriod.values,
          label: (v) => v.label,
          selected: _filter.period,
          keyPrefix: 'sheet-period',
          onSelect: (v) =>
              setState(() => _filter = _filter.copyWith(period: v)),
        ),
        const SizedBox(height: AppSpacing.xl + AppSpacing.xs),
        _Section<AppCategory?>(
          title: '카테고리',
          options: const [null, ...historyCategories],
          label: (v) => v?.label ?? '전체',
          selected: _filter.category,
          keyPrefix: 'sheet-category',
          onSelect: (v) =>
              setState(() => _filter = _filter.copyWith(category: () => v)),
        ),
        const SizedBox(height: 87),
        AppPrimaryButton(
          label: HistoryFilterSheet.apply,
          onPressed: () => Navigator.of(context).pop(_filter),
        ),
      ],
    );
  }
}

class _Section<T> extends StatelessWidget {
  const _Section({
    required this.title,
    required this.options,
    required this.label,
    required this.selected,
    required this.keyPrefix,
    required this.onSelect,
  });

  final String title;
  final List<T> options;
  final String Function(T) label;
  final T selected;
  final String keyPrefix;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
          child: Text(title, style: AppText.of(17, weight: AppText.semiBold)),
        ),
        const SizedBox(height: AppSpacing.s),
        Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          children: [
            for (final o in options)
              AppFilterChip(
                key: ValueKey('$keyPrefix-${label(o)}'),
                label: label(o),
                selected: o == selected,
                onTap: () => onSelect(o),
              ),
          ],
        ),
      ],
    );
  }
}
