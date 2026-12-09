import 'package:flutter/material.dart';

import '../../api/analysis_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../theme/risk_level.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_primary_button.dart';
import '../../widgets/dongjeon_character.dart';
import 'summary_tab.dart' show formatAnalyzedDate;

/// 근거 상세 시트를 열어요 (Figma `43:3081`, `43:2869`, `43:3015`).
///
/// "꺼도 되는 항목 확인하기"를 눌러 닫으면 true를 돌려줘요.
Future<bool?> showEvidenceSheet(
  BuildContext context, {
  required SignalCard card,
  required DateTime analyzedAt,
  required bool hasOptionalItems,
}) {
  return showAppBottomSheet<bool>(
    context,
    builder: (_) => EvidenceSheet(
      card: card,
      analyzedAt: analyzedAt,
      hasOptionalItems: hasOptionalItems,
    ),
  );
}

class EvidenceSheet extends StatelessWidget {
  const EvidenceSheet({
    super.key,
    required this.card,
    required this.analyzedAt,
    required this.hasOptionalItems,
  });

  static const showOptionalLabel = '꺼도 되는 항목 확인하기';
  static const backToResultLabel = '분석 결과 자세히 보러가기';
  static const confirmLabel = '확인';
  static const articlePrefix = '개인정보 처리방침 ';
  static const lawLabel = '관련 법';
  static const lawCaption = '법 조문을 쉽게 풀어 쓴 거예요. 정확한 내용은 국가법령정보센터에서 확인해 주세요.';

  final SignalCard card;
  final DateTime analyzedAt;
  final bool hasOptionalItems;

  @override
  Widget build(BuildContext context) {
    final level = card.level;
    // 디자인: 보통은 결과로 돌아가고, 주의·위험은 꺼도 되는 항목으로 가요.
    final goesToOptional = level != RiskLevel.normal && hasOptionalItems;
    final buttonLabel = switch (level) {
      RiskLevel.normal => backToResultLabel,
      _ => goesToOptional ? showOptionalLabel : confirmLabel,
    };
    // 근거가 여러 개여도 대표 근거(첫 번째)를 보여줘요 (docs/api.md).
    final evidence = card.evidence.firstOrNull;
    final note = card.note;
    final legal = card.legalBasis;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(child: DongjeonCharacter(level, size: 115)),
        const SizedBox(height: AppSpacing.l),
        Text(
          level.label,
          textAlign: TextAlign.center,
          style: AppText.title(20, color: level.color),
        ),
        Text(
          card.fieldLabel,
          textAlign: TextAlign.center,
          style: AppText.of(
            14,
            weight: AppText.semiBold,
            color: AppColors.textLabel,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('왜 ‘${level.label}’인가요?', style: _label),
              const SizedBox(height: AppSpacing.s),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${card.title}. ',
                      style: _body.copyWith(
                        fontWeight: AppText.bold,
                        color: level.color,
                      ),
                    ),
                    TextSpan(text: card.reason),
                  ],
                ),
                style: _body,
              ),
              if (evidence != null) ...[
                const SizedBox(height: AppSpacing.xxl),
                _EvidenceBox(evidence: evidence, analyzedAt: analyzedAt),
              ],
              if (legal != null) ...[
                const SizedBox(height: AppSpacing.xxl),
                _LawBox(legal: legal),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxxl),
        if (note != null) ...[
          Text(
            note.replaceAll('. ', '.\n'),
            textAlign: TextAlign.center,
            style: AppText.of(
              16,
              weight: AppText.semiBold,
              color: AppColors.main,
              height: 1.2,
            ),
          ),
          const SizedBox(height: AppSpacing.l),
        ],
        AppPrimaryButton(
          label: buttonLabel,
          onPressed: () => Navigator.of(context).pop(goesToOptional),
        ),
        // 디자인의 버튼 아래 여백 64 - 시트 틀의 아래 여백 30
        const SizedBox(height: 34),
      ],
    );
  }
}

final _label = AppText.of(
  14,
  weight: AppText.semiBold,
  color: AppColors.textLabel,
);

final _body = AppText.of(15, weight: AppText.semiBold);

/// 관련 법 상자: 법 이름·조문 + 쉬운 설명 (`prompts/rules.md` 8절).
/// Figma에 없는 부분이라 약관 원문 상자와 같은 모양으로 맞췄어요 (`docs/design-map.md` 확인할 것).
class _LawBox extends StatelessWidget {
  const _LawBox({required this.legal});

  final LegalBasis legal;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(EvidenceSheet.lawLabel, style: _label),
        const SizedBox(height: AppSpacing.s),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.ml,
            vertical: AppSpacing.m,
          ),
          decoration: BoxDecoration(
            color: AppColors.background,
            border: Border.all(color: AppColors.chip),
            borderRadius: BorderRadius.circular(AppRadius.m),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                legal.citation,
                style: _body.copyWith(fontWeight: AppText.bold),
              ),
              Text(
                legal.title,
                style: AppText.of(
                  13,
                  weight: AppText.medium,
                  color: AppColors.textCaption,
                ),
              ),
              const SizedBox(height: AppSpacing.s),
              Text(legal.plain, style: _body),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
          child: Text(
            EvidenceSheet.lawCaption,
            style: AppText.of(12, color: AppColors.textCaption),
          ),
        ),
      ],
    );
  }
}

/// 약관 원문 상자 + 조항 번호. 분석 날짜도 같이 보여줘요.
class _EvidenceBox extends StatelessWidget {
  const _EvidenceBox({required this.evidence, required this.analyzedAt});

  final Evidence evidence;
  final DateTime analyzedAt;

  @override
  Widget build(BuildContext context) {
    final article = evidence.article;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 글자를 키우면 분석일이 아랫줄로 내려가요.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.m,
          children: [
            Text('약관 원문', style: _label),
            Text(
              '분석일 ${formatAnalyzedDate(analyzedAt)}',
              style: AppText.of(12, color: AppColors.textCaption),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.ml,
            vertical: AppSpacing.m,
          ),
          decoration: BoxDecoration(
            color: AppColors.background,
            border: Border.all(color: AppColors.chip),
            borderRadius: BorderRadius.circular(AppRadius.m),
          ),
          child: Text(evidence.text, style: _body),
        ),
        if (article != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
            child: Text(
              '${EvidenceSheet.articlePrefix}$article',
              style: AppText.of(
                14,
                weight: AppText.medium,
                color: AppColors.textCaption,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
