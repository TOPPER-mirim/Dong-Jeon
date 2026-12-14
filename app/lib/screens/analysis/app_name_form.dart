import 'package:flutter/material.dart';

import '../../api/analysis_result.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';

/// "어떤 앱인지 알려 주세요" (Figma `269:7978`, T45).
/// AI가 앱 이름을 찾지 못한 결과의 종합 카드 안에 나와요.
class AppNameForm extends StatefulWidget {
  const AppNameForm({
    super.key,
    required this.initialCategory,
    required this.onSave,
    required this.onLater,
  });

  static const title = '어떤 앱인지 알려 주세요';
  static const body = '기록에서 찾기 쉽고, 같은 종류 앱과 비교할 수 있어요.';
  static const laterLabel = '나중에';
  static const saveLabel = '저장';
  static const maxLength = 30;

  /// AI가 고른 종류. 기타면 아무것도 고르지 않은 채로 시작해요.
  final AppCategory initialCategory;

  /// 종류를 고르지 않으면 [initialCategory]로 저장해요.
  final void Function(String name, AppCategory category) onSave;
  final VoidCallback onLater;

  @override
  State<AppNameForm> createState() => _AppNameFormState();
}

class _AppNameFormState extends State<AppNameForm> {
  final _name = TextEditingController();
  late AppCategory? _category = widget.initialCategory == AppCategory.etc
      ? null
      : widget.initialCategory;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    FocusScope.of(context).unfocus();
    widget.onSave(name, _category ?? widget.initialCategory);
  }

  @override
  Widget build(BuildContext context) {
    final canSave = _name.text.trim().isNotEmpty;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.ml),
      borderSide: BorderSide(color: color),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          AppNameForm.title,
          style: AppText.of(18, weight: AppText.bold, height: 1.15),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          AppNameForm.body,
          style: AppText.of(15, color: AppColors.textMuted, height: 1.4),
        ),
        const SizedBox(height: AppSpacing.l),
        TextField(
          key: const ValueKey('app-name'),
          controller: _name,
          maxLength: AppNameForm.maxLength,
          textInputAction: TextInputAction.done,
          style: AppText.of(16),
          decoration: InputDecoration(
            hintText: '앱 이름',
            hintStyle: AppText.of(16, color: AppColors.textHint),
            counterText: '',
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: 13,
            ),
            enabledBorder: border(AppColors.inputBorder),
            focusedBorder: border(AppColors.main),
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: AppSpacing.m),
        Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          children: [
            for (final category in AppCategory.values)
              _CategoryChip(
                category,
                selected: category == _category,
                onTap: () => setState(
                  () => _category = category == _category ? null : category,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        Row(
          children: [
            Expanded(
              child: _FormButton(
                AppNameForm.laterLabel,
                background: AppColors.restBackground,
                foreground: AppColors.tabTextOn,
                onPressed: widget.onLater,
              ),
            ),
            const SizedBox(width: AppSpacing.ml),
            Expanded(
              child: _FormButton(
                AppNameForm.saveLabel,
                background: AppColors.main,
                foreground: AppColors.surface,
                onPressed: canSave ? _save : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip(
    this.category, {
    required this.selected,
    required this.onTap,
  });

  final AppCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.main : AppColors.chip,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.l,
              vertical: AppSpacing.s,
            ),
            child: Text(
              category.label,
              style: AppText.of(
                16,
                weight: selected ? AppText.semiBold : AppText.regular,
                color: selected ? AppColors.surface : AppColors.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FormButton extends StatelessWidget {
  const _FormButton(
    this.label, {
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: AppColors.toggleOff,
        disabledForegroundColor: AppColors.surface,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: AppText.fontFamily,
          fontSize: 17,
          fontWeight: AppText.semiBold,
        ),
      ),
    );
  }
}
