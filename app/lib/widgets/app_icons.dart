import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Figma에서 내보낸 아이콘 경로
abstract final class AppIconAssets {
  static const _dir = 'assets/icons';

  static const tabHomeOn = '$_dir/tab_home_on.svg';
  static const tabHomeOffSquare = '$_dir/tab_home_off_square.svg';
  static const tabHomeOffMark = '$_dir/tab_home_off_mark.svg';
  static const tabHistoryOn = '$_dir/tab_history_on.svg';
  static const tabHistoryOff = '$_dir/tab_history_off.svg';
  static const tabExploreOn = '$_dir/tab_explore_on.svg';
  static const tabExploreOff = '$_dir/tab_explore_off.svg';
  static const arrowRight = '$_dir/arrow_right.svg';

  /// 아래를 향한 모양이라 시계 방향으로 90도 돌려서 뒤로가기로 써요.
  static const arrowLeft = '$_dir/arrow_left.svg';
  static const search = '$_dir/search.svg';
  static const searchTyping = '$_dir/search_typing.svg';
  static const searchResult = '$_dir/search_result.svg';
  static const filter = '$_dir/filter.svg';
  static const filterOn = '$_dir/filter_on.svg';
  static const closeSquare = '$_dir/close_square.svg';
  static const sheetHandle = '$_dir/sheet_handle.svg';

  /// 동종 앱 비교의 쇼핑 카테고리 아이콘 (33×33)
  static const categoryShopping = '$_dir/category_shopping.svg';

  /// 나머지 카테고리 아이콘 (32×32, Figma `269:6101`)
  static const categorySns = '$_dir/category_sns.svg';
  static const categoryGame = '$_dir/category_game.svg';
  static const categoryStudy = '$_dir/category_study.svg';
  static const categoryEtc = '$_dir/category_etc.svg';

  /// 비교 배지의 ▲ ▼ = (16×16)
  static const badgeTriangle = '$_dir/badge_triangle.svg';
  static const badgeTriangleDown = '$_dir/badge_triangle_down.svg';
  static const badgeEqual = '$_dir/badge_equal.svg';
}

/// 목록 행 오른쪽의 `>` 아이콘 (24×24)
class ArrowRightIcon extends StatelessWidget {
  const ArrowRightIcon({super.key, this.color});

  /// null이면 원본의 회색
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 24,
      child: Center(
        // 원본은 아래를 향한 모양이라 반시계 방향으로 90도 돌려요.
        child: RotatedBox(
          quarterTurns: 3,
          child: SvgPicture.asset(
            AppIconAssets.arrowRight,
            colorFilter: color == null
                ? null
                : ColorFilter.mode(color!, BlendMode.srcIn),
          ),
        ),
      ),
    );
  }
}
