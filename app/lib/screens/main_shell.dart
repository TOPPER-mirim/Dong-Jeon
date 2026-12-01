import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/analysis_result.dart';
import '../floating/floating_button.dart';
import '../widgets/app_bottom_sheet.dart';
import '../widgets/app_gnb.dart';
import 'explore_screen.dart';
import 'history_screen.dart';
import 'home/floating_card.dart';
import 'home_screen.dart';

/// 다른 화면이 "둘러보기"를 열어 달라고 할 때 쓰는 신호 (비교 탭 T23의 "다른 쇼핑 앱과 비교해 보기").
class ExploreRequest {
  const ExploreRequest(this.category);

  /// null이면 "전체"
  final AppCategory? category;
}

final exploreRequests = ValueNotifier<ExploreRequest?>(null);

/// 결과 화면 등 위에 쌓인 화면을 닫고 둘러보기 탭을 열어요. [category]가 있으면 그 칩을 골라 둬요.
void openExplore(BuildContext context, {AppCategory? category}) {
  exploreRequests.value = ExploreRequest(category);
  Navigator.of(context).popUntil((route) => route.isFirst);
}

/// GNB + 탭 3개. 탭을 옮겨도 각 화면의 상태는 유지돼요.
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initialTab = AppTab.home});

  final AppTab initialTab;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late AppTab _tab = widget.initialTab;
  StreamSubscription<String>? _floatingActions;

  @override
  void initState() {
    super.initState();
    exploreRequests.addListener(_onExploreRequest);
    // 플로팅 메뉴(T26)로 앱을 열었을 때
    final floating = FloatingButton.instance;
    _floatingActions = floating.actions.listen(_onFloatingAction);
    floating.init();
  }

  @override
  void dispose() {
    exploreRequests.removeListener(_onExploreRequest);
    _floatingActions?.cancel();
    super.dispose();
  }

  void _onFloatingAction(String action) {
    if (!mounted || action != FloatingButton.actionGuide) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _select(AppTab.home);
    showAppBottomSheet<void>(
      context,
      builder: (_) => const FloatingGuideSheet(),
    );
  }

  void _onExploreRequest() {
    if (exploreRequests.value != null) _select(AppTab.explore);
  }

  void _select(AppTab tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: PopScope(
        // 기록·둘러보기에서 뒤로가기를 누르면 먼저 홈으로 가요.
        canPop: _tab == AppTab.home,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _select(AppTab.home);
        },
        child: Scaffold(
          body: Column(
            children: [
              AppGnb(current: _tab, onSelect: _select),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: IndexedStack(
                    index: _tab.index,
                    // AppTab 순서와 같아야 해요.
                    children: [
                      const HomeScreen(),
                      HistoryScreen(),
                      const ExploreScreen(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
