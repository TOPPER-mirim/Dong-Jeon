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
import 'home/inspect_card.dart' show InspectTab;
import 'home/inspect_request.dart';

/// 기록 (Figma `30:1753`, T24. 최종 디자인 `272:10978` 목록, `272:11185` 삭제, `272:10039` 필터 적용,
/// `272:12166` 조건 없음, `272:11397` 기록 없음, T49)
///
/// - 위쪽 칩(전체/보통/주의/위험)은 등급만 바꾸고, 목록은 오늘/이번 주/이전으로 묶어요.
/// - 필터 시트에서 기간·카테고리를 고르면 "적용 중" 줄과 "총 N건" 목록으로 바뀌어요.
/// - 행을 누르면 저장된 결과로 결과 화면을 열어요. 왼쪽으로 밀면 "삭제" 버튼이 나와요.
class HistoryScreen extends StatefulWidget {
  HistoryScreen({
    super.key,
    AnalysisHistoryStore? store,
    DateTime Function()? now,
  }) : store = store ?? AnalysisHistoryStore.instance,
       now = now ?? DateTime.now;

  final AnalysisHistoryStore store;
  final DateTime Function() now;

  static const emptyTitle = '아직 검사한 앱이 없어요';
  static const emptyBody = '가입하기 전에 약관을 검사하면 여기에 남아요.\n기록은 이 기기에만 저장돼요.';
  static const emptyAction = '약관 검사하러 가기';
  static const noMatchTitle = '조건에 맞는 기록이 없어요';
  static const noMatchBody = '조건을 바꾸거나 초기화해 보세요.';
  static const resetFilter = '필터 초기화';
  static const deleteLabel = '삭제';
  static const deleted = '기록을 삭제했어요';
  static const undo = '되돌리기';

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  HistoryFilter _filter = HistoryFilter.none;

  /// 삭제 버튼이 열린 행 (한 번에 하나만)
  String? _swipedId;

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

  void _setFilter(HistoryFilter filter) => setState(() {
    _filter = filter;
    _swipedId = null;
  });

  Future<void> _openFilter() async {
    final now = widget.now();
    final picked = await showHistoryFilterSheet(
      context,
      _filter,
      count: (f) => f.apply(widget.store.records, now).length,
    );
    if (picked != null && mounted) _setFilter(picked);
  }

  void _open(HistoryRecord record) {
    if (_swipedId != null) {
      setState(() => _swipedId = null);
      return;
    }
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
    setState(() => _swipedId = null);
    widget.store.remove(record.id);
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        _deletedToast(() {
          messenger.hideCurrentSnackBar();
          widget.store.restore(record);
        }),
      );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    if (!store.loaded) return const Center(child: CircularProgressIndicator());
    if (store.records.isEmpty) {
      return EmptyMessage(
        character: RiskLevel.normal,
        title: HistoryScreen.emptyTitle,
        body: HistoryScreen.emptyBody,
        actionLabel: HistoryScreen.emptyAction,
        onAction: () => openInspect(context, InspectTab.file),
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
        if (_filter.isDetailed) ...[
          const SizedBox(height: AppSpacing.xl),
          _AppliedBar(
            summary: _filter.summary,
            onReset: () => _setFilter(HistoryFilter.none),
          ),
        ],
        const SizedBox(height: AppSpacing.xxl),
        if (records.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 80),
            child: EmptyMessage(
              title: HistoryScreen.noMatchTitle,
              body: HistoryScreen.noMatchBody,
              actionLabel: HistoryScreen.resetFilter,
              outlinedAction: true,
              onAction: () => _setFilter(HistoryFilter.none),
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
              selected: _filter.level == level,
              // 등급만 바꾸고 시트에서 고른 기간·카테고리는 그대로 둬요.
              onTap: () => _setFilter(_filter.copyWith(level: () => level)),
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
          _SwipeToDelete(
            key: ValueKey('history-${r.id}'),
            id: r.id,
            open: _swipedId == r.id,
            onOpenChanged: (open) =>
                setState(() => _swipedId = open ? r.id : null),
            onDelete: () => _delete(r),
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

/// "기록을 삭제했어요 · 되돌리기" 토스트 (Figma `272:11392`)
SnackBar _deletedToast(VoidCallback onUndo) {
  return SnackBar(
    behavior: SnackBarBehavior.floating,
    backgroundColor: AppColors.textPrimary,
    elevation: 0,
    margin: const EdgeInsets.fromLTRB(
      AppSpacing.screen,
      0,
      AppSpacing.screen,
      AppSpacing.xxl,
    ),
    padding: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.m),
    ),
    content: Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 18, 0, 18),
            child: Text(
              HistoryScreen.deleted,
              style: AppText.of(
                16,
                weight: AppText.medium,
                color: AppColors.surface,
                height: 18 / 16,
              ),
            ),
          ),
        ),
        InkWell(
          onTap: onUndo,
          borderRadius: BorderRadius.circular(AppRadius.m),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.l,
              18,
              AppSpacing.screen,
              18,
            ),
            child: Text(
              HistoryScreen.undo,
              style: AppText.of(
                16,
                weight: AppText.bold,
                color: AppColors.main,
                height: 18 / 16,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// 필터 시트 조건이 걸려 있을 때 "적용 중 위험 · 3개월 이내 [초기화]" (Figma `272:10039`)
class _AppliedBar extends StatelessWidget {
  const _AppliedBar({required this.summary, required this.onReset});

  final String summary;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Container(
        padding: const EdgeInsets.only(left: 18),
        decoration: BoxDecoration(
          color: AppColors.chip,
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
        child: Row(
          children: [
            Text(
              '적용 중',
              style: AppText.of(16, weight: AppText.semiBold, height: 1),
            ),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.of(
                  16,
                  weight: AppText.medium,
                  color: AppColors.textDesc,
                  height: 1,
                ),
              ),
            ),
            InkWell(
              key: const ValueKey('history-filter-reset'),
              onTap: onReset,
              borderRadius: BorderRadius.circular(AppRadius.m),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.l, 14, 18, 14),
                child: Text(
                  '초기화',
                  style: AppText.of(
                    16,
                    weight: AppText.bold,
                    color: AppColors.main,
                    height: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 왼쪽으로 밀면 오른쪽에 빨간 "삭제" 버튼이 나와요 (Figma `272:11388`).
/// 반쯤 넘게 밀면 열린 채로 멈추고, 버튼을 눌러야 지워요.
class _SwipeToDelete extends StatefulWidget {
  const _SwipeToDelete({
    super.key,
    required this.id,
    required this.open,
    required this.onOpenChanged,
    required this.onDelete,
    required this.child,
  });

  final String id;
  final bool open;
  final ValueChanged<bool> onOpenChanged;
  final VoidCallback onDelete;
  final Widget child;

  static const buttonWidth = 90.0;

  @override
  State<_SwipeToDelete> createState() => _SwipeToDeleteState();
}

class _SwipeToDeleteState extends State<_SwipeToDelete> {
  /// 손가락으로 끄는 중일 때의 위치. null이면 [_SwipeToDelete.open]을 따라가요.
  double? _drag;

  double get _rest => widget.open ? -_SwipeToDelete.buttonWidth : 0;

  @override
  Widget build(BuildContext context) {
    final dx = _drag ?? _rest;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => setState(() => _drag = _rest),
      onHorizontalDragUpdate: (d) => setState(() {
        _drag = ((_drag ?? _rest) + d.delta.dx).clamp(
          -_SwipeToDelete.buttonWidth,
          0.0,
        );
      }),
      onHorizontalDragEnd: (d) {
        final open = d.primaryVelocity != null && d.primaryVelocity!.abs() > 300
            ? d.primaryVelocity! < 0
            : (_drag ?? _rest) < -_SwipeToDelete.buttonWidth / 2;
        setState(() => _drag = null);
        widget.onOpenChanged(open);
      },
      child: ClipRect(
        child: Stack(
          children: [
            Positioned(
              top: 0,
              right: 0,
              bottom: 0,
              width: _SwipeToDelete.buttonWidth,
              child: Material(
                color: AppColors.red,
                child: InkWell(
                  key: ValueKey('history-delete-${widget.id}'),
                  onTap: widget.onDelete,
                  child: Center(
                    child: Text(
                      HistoryScreen.deleteLabel,
                      style: AppText.of(
                        16,
                        weight: AppText.semiBold,
                        color: AppColors.surface,
                        height: 18 / 16,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            AnimatedContainer(
              duration: _drag == null
                  ? const Duration(milliseconds: 180)
                  : Duration.zero,
              curve: Curves.easeOut,
              transform: Matrix4.translationValues(dx, 0, 0),
              color: AppColors.background,
              child: widget.child,
            ),
          ],
        ),
      ),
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
