import 'package:flutter/painting.dart';

import 'app_colors.dart';

/// 신호등 등급 → 라벨·색·캐릭터. 등급 표현은 반드시 여기서만 관리해요.
///
/// 코드 값(`name`)은 `docs/api.md`의 `level` 값과 같아요.
enum RiskLevel {
  normal(
    label: '보통',
    color: AppColors.main,
    textColor: AppColors.main,
    characterAsset: 'assets/characters/normal.png',
  ),
  caution(
    label: '주의',
    color: AppColors.yellow,
    textColor: AppColors.yellowText,
    characterAsset: 'assets/characters/caution.png',
  ),
  danger(
    label: '위험',
    color: AppColors.red,
    textColor: AppColors.red,
    characterAsset: 'assets/characters/danger.png',
  ),

  /// 디자인에 "확인 불가" 캐릭터는 없어요.
  unknown(
    label: '확인 불가',
    color: AppColors.gray,
    textColor: AppColors.gray,
    characterAsset: null,
  );

  const RiskLevel({
    required this.label,
    required this.color,
    required this.textColor,
    required this.characterAsset,
  });

  final String label;

  /// 점, 신호등 행 라벨에 쓰는 색
  final Color color;

  /// 목록 행의 작은 등급 글자 색
  final Color textColor;

  final String? characterAsset;

  /// 모르는 값은 지어내지 않고 "확인 불가"로 처리해요.
  static RiskLevel fromCode(String? code) {
    return RiskLevel.values.asNameMap()[code] ?? RiskLevel.unknown;
  }
}
