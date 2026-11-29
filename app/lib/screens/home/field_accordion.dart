import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/dongjeon_character.dart';
import 'home_assets.dart';
import 'home_texts.dart';

/// "동전은 아래 10가지를 확인해요" 아코디언 (Figma `47:1527`)
class FieldAccordionList extends StatelessWidget {
  const FieldAccordionList({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (index, guide) in homeFieldGuides.indexed) ...[
          if (index > 0) const SizedBox(height: AppSpacing.l),
          _FieldAccordion(
            key: ValueKey('field-guide-${index + 1}'),
            number: index + 1,
            guide: guide,
            // 디자인처럼 첫 항목은 펼쳐 둬요.
            initiallyOpen: index == 0,
          ),
        ],
      ],
    );
  }
}

class _FieldAccordion extends StatefulWidget {
  const _FieldAccordion({
    super.key,
    required this.number,
    required this.guide,
    required this.initiallyOpen,
  });

  final int number;
  final HomeFieldGuide guide;
  final bool initiallyOpen;

  @override
  State<_FieldAccordion> createState() => _FieldAccordionState();
}

class _FieldAccordionState extends State<_FieldAccordion> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.l),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Semantics(
            button: true,
            expanded: _open,
            child: InkWell(
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Row(
                  children: [
                    _NumberBadge(widget.number),
                    const SizedBox(width: AppSpacing.l),
                    Expanded(
                      child: Text(
                        widget.guide.title,
                        style: AppText.of(
                          16,
                          weight: AppText.medium,
                          color: AppColors.accordionTitle,
                          height: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.m),
                    RotatedBox(
                      // 오른쪽 모양을 닫혔을 때는 아래로, 펼쳤을 때는 위로 돌려요.
                      quarterTurns: _open ? 3 : 1,
                      child: SvgPicture.asset(HomeAssets.chevron),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_open) _Details(widget.guide),
        ],
      ),
    );
  }
}

class _NumberBadge extends StatelessWidget {
  const _NumberBadge(this.number);

  final int number;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.numberBadge,
        shape: BoxShape.circle,
      ),
      child: Text(
        '$number',
        textScaler: TextScaler.noScaling,
        style: AppText.of(14, color: AppColors.accordionTitle, height: 1.2),
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details(this.guide);

  final HomeFieldGuide guide;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.xl, 5, AppSpacing.xl, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            // 디자인처럼 문장마다 줄을 바꿔요.
            guide.description.replaceAll('. ', '.\n'),
            style: AppText.of(15, color: AppColors.textBody),
          ),
          const SizedBox(height: AppSpacing.l),
          Center(child: DongjeonCharacter(guide.exampleLevel, size: 73)),
          const SizedBox(height: 14),
          Text.rich(
            TextSpan(children: _spans(guide.example)),
            textAlign: TextAlign.center,
            style: AppText.of(15, color: guide.exampleLevel.textColor),
          ),
        ],
      ),
    );
  }

  /// `**` 사이의 글자만 굵게
  List<TextSpan> _spans(String text) => [
    for (final (index, part) in text.split('**').indexed)
      TextSpan(
        text: part,
        style: index.isOdd
            ? const TextStyle(fontWeight: AppText.semiBold)
            : null,
      ),
  ];
}
