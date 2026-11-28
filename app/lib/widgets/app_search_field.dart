import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_text.dart';
import 'app_icons.dart';

/// 검색창 (Figma `30:838`)
///
/// 상태 3가지: 비어 있음 / 입력 중 / 입력을 마침(검색 결과).
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    super.key,
    this.hint = '앱 이름으로 찾기',
    this.controller,
    this.onChanged,
  });

  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  late final TextEditingController _controller =
      widget.controller ?? TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_refresh);
    _focus.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _controller.removeListener(_refresh);
    if (widget.controller == null) _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _controller.text.isNotEmpty;
    final isResult = hasText && !_focus.hasFocus;
    final icon = isResult
        ? AppIconAssets.searchResult
        : (hasText || _focus.hasFocus)
        ? AppIconAssets.searchTyping
        : AppIconAssets.search;

    return GestureDetector(
      onTap: _focus.requestFocus,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screen,
          vertical: AppSpacing.xl,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.searchBorder),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 24,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(left: 2, top: 2, child: SvgPicture.asset(icon)),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.l),
            Expanded(
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                onChanged: widget.onChanged,
                onTapOutside: (_) => _focus.unfocus(),
                textInputAction: TextInputAction.search,
                style: AppText.of(
                  16,
                  weight: isResult ? AppText.semiBold : AppText.medium,
                  color: isResult ? AppColors.main : AppColors.textBody,
                ),
                decoration: InputDecoration.collapsed(
                  hintText: widget.hint,
                  hintStyle: AppText.of(
                    16,
                    weight: AppText.medium,
                    color: AppColors.textHint,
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
