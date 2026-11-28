import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import 'app_icons.dart';

/// 공통 바텀시트를 열어요. [builder]에는 시트 안 내용만 넣으면 돼요.
Future<T?> showAppBottomSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: AppColors.barrier,
    backgroundColor: AppColors.surface,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheet),
      ),
    ),
    builder: (context) => AppSheetFrame(child: builder(context)),
  );
}

/// 바텀시트 틀: 손잡이 + 닫기 버튼 + 내용 (Figma `43:2871`)
class AppSheetFrame extends StatelessWidget {
  const AppSheetFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Stack(
        children: [
          // 내용이 길면 시트 안에서 스크롤돼요.
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              52,
              AppSpacing.screen,
              30,
            ),
            child: child,
          ),
          Positioned(
            top: 13,
            left: 0,
            right: 0,
            child: Center(child: SvgPicture.asset(AppIconAssets.sheetHandle)),
          ),
          // 아이콘(32)의 위치는 오른쪽 24, 위 29. 터치 영역을 48로 넓혀요.
          Positioned(
            top: 21,
            right: 16,
            child: IconButton(
              tooltip: '닫기',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              onPressed: () => Navigator.of(context).maybePop(),
              icon: SvgPicture.asset(AppIconAssets.closeSquare),
            ),
          ),
        ],
      ),
    );
  }
}
