import 'package:flutter/widgets.dart';

import 'inspect_card.dart';

/// 다른 화면이 홈의 입력 탭을 열어 달라고 할 때 쓰는 신호 (분석 실패 화면의 "링크로 넣기" 등, T44).
class InspectRequest {
  const InspectRequest(this.tab);

  final InspectTab tab;
}

final inspectRequests = ValueNotifier<InspectRequest?>(null);

/// 위에 쌓인 화면을 닫고 홈의 [tab] 입력을 열어요.
void openInspect(BuildContext context, InspectTab tab) {
  inspectRequests.value = InspectRequest(tab);
  Navigator.of(context).popUntil((route) => route.isFirst);
}
