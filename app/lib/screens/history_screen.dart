import 'package:flutter/material.dart';

import '../data/analysis_history.dart';
import '../data/history_filter.dart';
import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';
import '../theme/risk_level.dart';
import '../widgets/app_filter_button.dart';
import '../widgets/app_filter_chip.dart';
import '../widgets/app_list_row.dart';
import '../widgets/category_icon.dart';
import 'analysis/result_screen.dart';
import 'empty_message.dart';
import 'history/history_filter_sheet.dart';

/// 기록 (Figma `30:1753`, 필터 시트 `43:1324`, 필터 적용 `43:1854`, T24)
///
/// - 위쪽 칩(전체/보통/주의/위험)은 등급만 빠르게 거르고, 목록은 오늘/이번 주/이전으로 묶어요.
/// - 필터 시트에서 기간·카테고리를 고르면 칩 선택이 풀리고 필터 버튼이 켜지며 "총 N건" 목록으로 바뀌어요.
/// - 행을 누르면 저장된 결과로 결과 화면을 열어요. 왼쪽으로 밀면 지워요 (디자인에 없어서 간단히).
class HistoryScreen extends StatefulWidget {
  HistoryScreen({
    super.key,
    AnalysisHistoryStore? store,
    DateTime Function()? now,
  }) : store = store ?? AnalysisHistoryStore.instance,
       now = now ?? DateTime.now;

  final AnalysisHistoryStore store;
  final DateTime Function() now;

  static const emptyTitle = '아직 분석 기록이 없어요';
  static const emptyBody = '홈에서 약관을 분석하면 여기에 남아요.\n기록은 이 기기에만 저장돼요.';
  static const noMatchTitle = '조건에 맞는 기록이 없어요';
  static const deleted = '기록을 지웠어요';

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  HistoryFilter _filter = HistoryFilter.none;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_refresh);
    widget.store.load();
  }

  @override
  void dispose() {
    widget.store.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _openFilter() async {
    final picked = await showHistoryFilterSheet(context, _filter);
    if (picked != null && mounted) setState(() => _filter = picked);
  }

  void _open(HistoryRecord record) {
    final result = record.toResult();
    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('이 기록은 열 수 없어요. 앱을 업데이트해 주세요.')),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(
          result: result,
          onRename: (name, category) =>
              widget.store.rename(record.id, name, category),
        ),
      ),
    );
  }

  void _delete(HistoryRecord record) {
    widget.store.remove(record.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text(HistoryScreen.deleted),
          action: SnackBarAction(
            label: '되돌리기',
            onPressed: () => widget.store.restore(record),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    if (!store.loaded) return const Center(child: CircularProgressIndicator());
    if (store.records.isEmpty) {
      return const EmptyMessage(
        title: HistoryScreen.emptyTitle,
        body: HistoryScreen.emptyBody,
      );
    }
    final now = widget.now();
    final records = _filter.apply(store.records, now);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.xxxl,
        AppSpacing.screen,
        AppSpacing.xxxl,
      ),
      children: [
        _chips(),
        const SizedBox(height: AppSpacing.xxl),
        if (records.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 80),
            child: EmptyMessage(
              title: HistoryScreen.noMatchTitle,
              body: '필터를 바꿔 보세요.',
            ),
          )
        else if (_filter.isDetailed)
          _group('총 ${records.length}건', records, now, muted: true)
        else
          for (final e in groupRecords(records, now).entries) ...[
            _group(e.key.label, e.value, now),
            const SizedBox(height: AppSpacing.xxl),
          ],
      ],
    );
  }

  Widget _chips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
      child: Row(
        children: [
          for (final level in const [
            null,
            RiskLevel.normal,
            RiskLevel.caution,
            RiskLevel.danger,
          ]) ...[
            AppFilterChip(
              key: ValueKey('history-chip-${level?.name ?? 'all'}'),
              label: level?.label ?? '전체',
              selected: !_filter.isDetailed && _filter.level == level,
              onTap: () =>
                  setState(() => _filter = HistoryFilter(level: level)),
            ),
            const SizedBox(width: AppSpacing.s),
          ],
          AppFilterButton(selected: _filter.isDetailed, onTap: _openFilter),
        ],
      ),
    );
  }

  Widget _group(
    String title,
    List<HistoryRecord> records,
    DateTime now, {
    bool muted = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
          child: Text(
            title,
            style: muted
                ? AppText.of(14, color: AppColors.textCaption)
                : AppText.of(14, weight: AppText.semiBold),
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        const Divider(height: 1, thickness: 1, color: AppColors.divider),
        for (final r in records)
          Dismissible(
            key: ValueKey('history-${r.id}'),
            direction: DismissDirection.endToStart,
            onDismissed: (_) => _delete(r),
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: AppSpacing.xxl),
              color: AppColors.red,
              child: Text(
                '지우기',
                style: AppText.of(
                  15,
                  weight: AppText.semiBold,
                  color: AppColors.surface,
                ),
              ),
            ),
            child: AppListRow(
              appName: r.displayName,
              level: r.overall,
              caption: historyCaption(r, now),
              icon: CategoryAppIcon(r.category),
              showArrow: r.appName != null,
              unnamed: r.appName == null,
              trailing: r.appName == null
                  ? _NameButton(onTap: () => _open(r))
                  : null,
              onTap: () => _open(r),
            ),
          ),
      ],
    );
  }
}

/// 이름 없는 기록의 "이름 넣기" (Figma `269:7486`). 결과를 열면 이름을 넣을 수 있어요.
class _NameButton extends StatelessWidget {
  const _NameButton({required this.onTap});

  static const label = '이름 넣기';

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.sectionTint,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.l,
            vertical: AppSpacing.m,
          ),
          child: Text(
            label,
            style: AppText.of(
              13,
              weight: AppText.bold,
              color: AppColors.main,
              height: 1.2,
            ),
          ),
        ),
      ),
    );
  }
}
