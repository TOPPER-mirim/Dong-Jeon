import 'package:flutter/material.dart';

import '../../api/analysis_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../theme/risk_level.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_primary_button.dart';
import '../../widgets/dashed_border.dart';
import '../../widgets/dongjeon_character.dart';
import 'summary_tab.dart' show formatAnalyzedDate;

/// 근거 상세 시트를 열어요 (Figma `269:6706`, `281:14699`, `281:14778`, `281:14851`).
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
  static const articlePrefix = '개인정보 처리방침 ';
  static const lawLabel = '관련 법';
  static const lawCaption = '이해를 돕기 위한 안내예요. 법률 자문이 아니에요.';
  static const noEvidence = '관련 문장을 찾지 못했어요';
  static const checkLabel = '직접 확인하는 방법';
  static const checkSupport = '찾지 못하면 앱 고객센터에 물어보세요';

  /// 확인 불가 항목을 처리방침에서 직접 찾을 때 쓸 검색어
  static const searchWords = <String, List<String>>{
    'collected_items': ['수집 항목', '개인정보 항목'],
    'purposes': ['이용 목적', '처리 목적'],
    'retention': ['보유 기간', '보관', '파기'],
    'third_party': ['제3자', '제공받는 자'],
    'outsourcing': ['위탁', '수탁'],
    'overseas_transfer': ['국외', '해외', '이전'],
    'ads_marketing': ['광고', '마케팅', '행태정보'],
    'location': ['위치정보', 'GPS'],
    'children_under_14': ['아동', '14세', '법정대리인'],
    'withdrawal': ['동의 철회', '회원 탈퇴'],
  };

  static String searchText(String field) {
    final words = searchWords[field];
    if (words == null) return '처리방침에서 직접 찾아보세요';
    return "처리방침에서 ${words.map((w) => "'$w'").join(', ')} 같은 말을 검색해 보세요";
  }

  final SignalCard card;
  final DateTime analyzedAt;
  final bool hasOptionalItems;

  @override
  Widget build(BuildContext context) {
    final level = card.level;
    final unknown = level == RiskLevel.unknown;
    // 주의·위험은 꺼도 되는 항목으로 가고, 나머지는 결과로 돌아가요.
    final goesToOptional =
        (level == RiskLevel.caution || level == RiskLevel.danger) &&
        hasOptionalItems;
    // 근거가 여러 개여도 대표 근거(첫 번째)를 보여줘요 (docs/api.md).
    final evidence = card.evidence.firstOrNull;
    final note = card.note;
    // 찾지 못한 내용에는 판정이 없어서, 관련 법 대신 직접 확인하는 방법을 알려줘요.
    final legal = unknown ? null : card.legalBasis;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(child: DongjeonCharacter(level, size: 115)),
        const SizedBox(height: AppSpacing.xxl),
        Text(
          level.label,
          textAlign: TextAlign.center,
          style: AppText.title(22, color: level.color),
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
        const SizedBox(height: AppSpacing.xxl),
        Text('왜 ‘${level.label}’인가요?', style: _label),
        const SizedBox(height: AppSpacing.s),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${card.title}. ',
                style: TextStyle(
                  fontWeight: AppText.bold,
                  // 확인 불가의 연한 회색은 글로 읽기 어려워서 진한 회색을 써요.
                  color: unknown ? AppColors.textBody : level.color,
                ),
              ),
              TextSpan(text: card.reason),
            ],
          ),
          style: AppText.of(16),
        ),
        if (evidence != null || unknown) ...[
          const SizedBox(height: AppSpacing.xxl),
          _EvidenceBox(evidence: evidence, analyzedAt: analyzedAt),
        ],
        if (legal != null) ...[
          const SizedBox(height: AppSpacing.screen),
          _LawBox(legal: legal),
        ],
        if (unknown) ...[
          const SizedBox(height: AppSpacing.screen),
          _CheckYourself(field: card.field),
        ],
        const SizedBox(height: AppSpacing.xxxl),
        if (note != null) ...[
          _NoteText(note),
          const SizedBox(height: AppSpacing.xl),
        ],
        AppPrimaryButton(
          label: goesToOptional ? showOptionalLabel : backToResultLabel,
          onPressed: () => Navigator.of(context).pop(goesToOptional),
        ),
        // 디자인의 버튼 아래 여백 34 - 시트 틀의 아래 여백 30
        const SizedBox(height: AppSpacing.xs),
      ],
    );
  }
}

final _label = AppText.of(
  14,
  weight: AppText.semiBold,
  color: AppColors.textLabel,
  height: 1.2,
);

/// 첫 문장은 굵게, 나머지는 다음 줄에 보통 굵기로 보여줘요.
class _NoteText extends StatelessWidget {
  const _NoteText(this.note);

  final String note;

  @override
  Widget build(BuildContext context) {
    final lines = note.replaceAll('. ', '.\n').split('\n');
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: lines.first,
            style: const TextStyle(fontWeight: AppText.bold),
          ),
          for (final line in lines.skip(1)) TextSpan(text: '\n$line'),
        ],
      ),
      textAlign: TextAlign.center,
      style: AppText.of(15, color: AppColors.main),
    );
  }
}

/// 연한 파랑 동그라미 안의 숫자 (36×36)
class _NumberCircle extends StatelessWidget {
  const _NumberCircle(this.text, {this.weight = AppText.bold});

  final String text;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.numberBadge,
        shape: BoxShape.circle,
      ),
      child: Text(
        text,
        textScaler: TextScaler.noScaling,
        style: AppText.of(
          17,
          weight: weight,
          color: AppColors.main,
          height: 1.2,
        ),
      ),
    );
  }
}

/// 관련 법: 조문 번호 + 법 이름·조문(제목) + 쉬운 설명 (`prompts/rules.md` 8절)
class _LawBox extends StatelessWidget {
  const _LawBox({required this.legal});

  static const _line = BorderSide(color: AppColors.boxBorder);

  final LegalBasis legal;

  @override
  Widget build(BuildContext context) {
    // "제22조의2" → 22. 전체 조문은 옆의 굵은 글에 있어요.
    final number = RegExp(r'\d+').firstMatch(legal.article)?.group(0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(EvidenceSheet.lawLabel, style: _label),
        const SizedBox(height: AppSpacing.m),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: const BoxDecoration(
            border: Border(top: _line, bottom: _line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (number != null) ...[
                ExcludeSemantics(
                  child: _NumberCircle(number, weight: FontWeight.w400),
                ),
                const SizedBox(width: AppSpacing.ml),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${legal.citation} (${legal.title})',
                      style: AppText.of(16, weight: AppText.bold, height: 1.2),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      legal.plain,
                      style: AppText.of(14, color: AppColors.textDesc),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.l),
        Text(
          EvidenceSheet.lawCaption,
          style: AppText.of(12, color: AppColors.textCaption, height: 1.2),
        ),
      ],
    );
  }
}

/// 확인 불가: 처리방침에서 직접 찾아보는 방법 (Figma `281:14851`)
class _CheckYourself extends StatelessWidget {
  const _CheckYourself({required this.field});

  final String field;

  @override
  Widget build(BuildContext context) {
    final steps = [EvidenceSheet.searchText(field), EvidenceSheet.checkSupport];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(EvidenceSheet.checkLabel, style: _label),
        const SizedBox(height: AppSpacing.xl),
        for (final (i, step) in steps.indexed) ...[
          if (i > 0) const SizedBox(height: AppSpacing.m),
          Row(
            children: [
              _NumberCircle('${i + 1}'),
              const SizedBox(width: AppSpacing.ml),
              Expanded(
                child: Text(
                  step,
                  style: AppText.of(15, weight: AppText.medium, height: 1.3),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 약관 원문 상자 + 조항 번호. 분석 날짜도 같이 보여줘요.
class _EvidenceBox extends StatelessWidget {
  const _EvidenceBox({required this.evidence, required this.analyzedAt});

  /// null이면 점선 상자에 "관련 문장을 찾지 못했어요"를 보여줘요.
  final Evidence? evidence;
  final DateTime analyzedAt;

  @override
  Widget build(BuildContext context) {
    final evidence = this.evidence;
    final article = evidence?.article;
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
              style: AppText.of(12, color: AppColors.textCaption, height: 1.2),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.m),
        if (evidence == null)
          CustomPaint(
            foregroundPainter: const DashedBorderPainter(
              color: AppColors.boxDashed,
              radius: AppRadius.s,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: 20,
                horizontal: AppSpacing.m,
              ),
              child: Text(
                EvidenceSheet.noEvidence,
                textAlign: TextAlign.center,
                style: AppText.of(14, color: AppColors.textMuted, height: 1.2),
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: AppColors.chip,
              border: Border.all(color: AppColors.boxBorder),
              borderRadius: BorderRadius.circular(AppRadius.m),
            ),
            child: Text(
              evidence.text,
              style: AppText.of(15, weight: AppText.medium),
            ),
          ),
        if (article != null) ...[
          const SizedBox(height: AppSpacing.m),
          Text(
            '${EvidenceSheet.articlePrefix}$article',
            style: AppText.of(
              12,
              weight: AppText.semiBold,
              color: AppColors.textCaption,
              height: 1.2,
            ),
          ),
        ],
      ],
    );
  }
}
