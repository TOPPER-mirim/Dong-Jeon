import 'package:flutter/widgets.dart';

import '../theme/risk_level.dart';

/// 등급 색 점
class LevelDot extends StatelessWidget {
  const LevelDot(this.level, {super.key, this.size = 12});

  final RiskLevel level;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: level.color, shape: BoxShape.circle),
    );
  }
}
