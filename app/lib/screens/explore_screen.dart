import 'package:flutter/material.dart';

import '../api/analysis_result.dart';
import '../data/catalog.dart';
import '../data/date_labels.dart';
import '../data/history_filter.dart' show historyCategories;
import '../theme/app_metrics.dart';
import '../widgets/app_filter_chip.dart';
import '../widgets/app_list_row.dart';
import '../widgets/category_icon.dart';
import '../widgets/app_search_field.dart';
import 'analysis/result_screen.dart';
import 'empty_message.dart';
import 'home/inspect_card.dart' show InspectTab;
import 'home/inspect_request.dart';
import 'main_shell.dart';

/// 다른 앱 둘러보기 (Figma `43:486`, T25. 최종 디자인 `272:9983`·`272:10734`, T49)
///
/// 미리 분석한 앱(`assets/catalog.json`)을 검색·카테고리로 찾고, 누르면 저장된 결과로 결과 화면을 바로 열어요.
/// 이때는 기록에 남기지 않아요 (내가 분석한 것이 아니므로).
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({
    super.key,
    this.loadCatalog = Catalog.load,
    this.initialCategory,
  });

  final Future<Catalog> Function() loadCatalog;

  /// 비교 탭에서 "다른 쇼핑 앱과 비교해 보기"로 들어올 때
  final AppCategory? initialCategory;

  static const searchHint = '앱 이름으로 찾기';
  static const loadError = '앱 목록을 불러오지 못했어요';

  /// 검색 결과가 없을 때 (최종 디자인 `272:10734`, T49)
  static String noResultTitle(String query) => "'$query' 분석 결과가 없어요";
  static const noCategoryTitle = '이 카테고리에는 아직 앱이 없어요';
  static const noResultBody =
      '동전이 미리 분석한 앱 30여 개 중에서 찾았어요.\n직접 검사하면 바로 결과를 볼 수 있어요.';
  static const inspectLabel = '이 앱 직접 분석하기';

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  late final Future<Catalog> _catalog = widget.loadCatalog();
  final _search = TextEditingController();
  late AppCategory? _category = widget.initialCategory;

  @override
  void initState() {
    super.initState();
    exploreRequests.addListener(_onRequest);
    _search.addListener(_refresh);
  }

  @override
  void dispose() {
    exploreRequests.removeListener(_onRequest);
    _search.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  void _onRequest() {
    final request = exploreRequests.value;
    if (request == null) return;
    setState(() {
      _category = request.category;
      _search.clear();
    });
  }

  List<CatalogApp> _visible(Catalog catalog) {
    final q = searchKey(_search.text);
    return [
      for (final app in catalog.apps)
        if ((_category == null || app.category == _category) &&
            (q.isEmpty || searchKey(app.appName).contains(q)))
          app,
    ];
  }

  void _open(CatalogApp app) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ResultScreen(result: app.result)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Catalog>(
      future: _catalog,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const EmptyMessage(
            title: ExploreScreen.loadError,
            body: '앱을 다시 켜 주세요.',
          );
        }
        final catalog = snapshot.data;
        if (catalog == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final apps = _visible(catalog);
        final query = _search.text.trim();
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.xxxl,
                AppSpacing.screen,
                AppSpacing.xl,
              ),
              sliver: SliverToBoxAdapter(child: _header()),
            ),
            if (apps.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyMessage(
                  title: query.isEmpty
                      ? ExploreScreen.noCategoryTitle
                      : ExploreScreen.noResultTitle(query),
                  body: ExploreScreen.noResultBody,
                  actionLabel: ExploreScreen.inspectLabel,
                  onAction: () => openInspect(context, InspectTab.file),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  0,
                  AppSpacing.screen,
                  AppSpacing.xxxl,
                ),
                sliver: SliverList.builder(
                  itemCount: apps.length,
                  itemBuilder: (context, i) => _row(apps[i]),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _row(CatalogApp app) {
    final icon = app.icon;
    return AppListRow(
      key: ValueKey('explore-${app.appId}'),
      appName: app.appName,
      level: app.overall,
      caption: '${app.category.label} · ${dotDate(app.analyzedAt)} 기준',
      // 아이콘 주소가 없거나 못 받으면 카테고리 아이콘을 보여줘요 (docs/catalog.schema.json).
      icon: icon == null
          ? CategoryAppIcon(app.category)
          : Image.network(
              icon,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => CategoryAppIcon(app.category),
            ),
      onTap: () => _open(app),
    );
  }

  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSearchField(hint: ExploreScreen.searchHint, controller: _search),
        const SizedBox(height: AppSpacing.ml),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
          child: Row(
            children: [
              for (final c in [null, ...historyCategories]) ...[
                if (c != null) const SizedBox(width: AppSpacing.s),
                AppFilterChip(
                  key: ValueKey('explore-chip-${c?.name ?? 'all'}'),
                  label: c?.label ?? '전체',
                  selected: _category == c,
                  onTap: () => setState(() => _category = c),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
