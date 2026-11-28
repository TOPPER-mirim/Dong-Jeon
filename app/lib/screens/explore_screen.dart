import 'package:flutter/material.dart';

import 'placeholder_body.dart';

/// 다른 앱 둘러보기. 화면 내용은 T25에서 만들어요.
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderBody(title: '둘러보기', issue: 'T25');
  }
}
