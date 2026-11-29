import 'package:flutter/material.dart';

import '../api/analysis_result.dart';
import 'placeholder_body.dart';

/// 다른 앱 둘러보기. 화면 내용은 T25에서 만들어요.
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key, this.initialCategory});

  /// 비교 탭에서 들어올 때 미리 고를 카테고리. 필터는 T25에서 적용해요.
  final AppCategory? initialCategory;

  @override
  Widget build(BuildContext context) {
    return const PlaceholderBody(title: '둘러보기', issue: 'T25');
  }
}
