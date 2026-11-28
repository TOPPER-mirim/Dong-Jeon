import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../config.dart';
import '../widgets/app_primary_button.dart';
import 'dev/widget_preview_screen.dart';
import 'placeholder_body.dart';

/// 홈. 화면 내용은 T19에서 만들어요.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return PlaceholderBody(
      title: AppConfig.useMock ? '홈 (목업 모드)' : '홈',
      issue: 'T19',
      // 개발용 버튼은 설정하지 않으면 릴리스 빌드에 나타나지 않아요.
      action: kDebugMode || AppConfig.showPreview
          ? AppPrimaryButton(
              label: '공통 위젯 미리보기 (개발용)',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const WidgetPreviewScreen(),
                ),
              ),
            )
          : null,
    );
  }
}
