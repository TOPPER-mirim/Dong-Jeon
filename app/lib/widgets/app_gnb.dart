import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';
import 'app_icons.dart';

/// 하단 탭 순서 (디자인의 아이콘 순서)
enum AppTab {
  home('홈'),
  history('기록'),
  explore('둘러보기');

  const AppTab(this.label);

  final String label;
}

/// 탭 이동 바 (Figma GNB `14:1877`).
///
/// 이슈에는 "하단 탭"이라고 적혀 있지만 Figma의 모든 화면에서 GNB가 위에 있어서
/// Figma를 따라 화면 위쪽에 둬요.
class AppGnb extends StatelessWidget {
  const AppGnb({super.key, required this.current, required this.onSelect});

  final AppTab current;
  final ValueChanged<AppTab> onSelect;

  static const double _designHeight = 117;
  static const double _bottomPadding = 20;
  static const double _hitSize = 48;

  /// 아이콘 24 + 간격 40 = 64. 터치 영역 48을 두고 남는 16을 간격으로 써요.
  static const double _gap = 64 - _hitSize;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    // 터치 영역이 아이콘보다 12씩 크므로 아래 여백에서 그만큼 빼요.
    const bottom = _bottomPadding - (_hitSize - 24) / 2;

    return Container(
      height: math.max(_designHeight, topInset + _hitSize + bottom),
      alignment: Alignment.bottomCenter,
      padding: const EdgeInsets.only(bottom: bottom),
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
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final tab in AppTab.values) ...[
            if (tab.index > 0) const SizedBox(width: _gap),
            Semantics(
              button: true,
              selected: tab == current,
              label: tab.label,
              child: InkResponse(
                key: ValueKey('gnb-${tab.name}'),
                onTap: () => onSelect(tab),
                radius: _hitSize / 2,
                child: SizedBox.square(
                  dimension: _hitSize,
                  child: Center(
                    child: _TabIcon(tab: tab, selected: tab == current),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TabIcon extends StatelessWidget {
  const _TabIcon({required this.tab, required this.selected});

  final AppTab tab;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final Widget icon = switch ((tab, selected)) {
      (AppTab.home, true) => Center(
        child: SvgPicture.asset(AppIconAssets.tabHomeOn),
      ),
      // 선택 안 된 홈 아이콘은 테두리와 "i" 두 겹이에요.
      (AppTab.home, false) => Stack(
        alignment: Alignment.center,
        children: [
          SvgPicture.asset(AppIconAssets.tabHomeOffSquare),
          SvgPicture.asset(AppIconAssets.tabHomeOffMark),
        ],
      ),
      (AppTab.history, true) => Center(
        child: SvgPicture.asset(AppIconAssets.tabHistoryOn),
      ),
      (AppTab.history, false) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 1.5,
            top: 1.5,
            child: SvgPicture.asset(AppIconAssets.tabHistoryOff),
          ),
        ],
      ),
      (AppTab.explore, true) => Center(
        child: SvgPicture.asset(AppIconAssets.tabExploreOn),
      ),
      (AppTab.explore, false) => Center(
        child: SvgPicture.asset(AppIconAssets.tabExploreOff),
      ),
    };
    return SizedBox.square(dimension: 24, child: icon);
  }
}
