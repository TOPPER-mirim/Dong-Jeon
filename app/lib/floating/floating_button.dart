import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 다른 앱 위에 떠 있는 「동전」 버튼 (T26). Android에서만 써요.
///
/// 버튼·메뉴·드래그 삭제는 네이티브 서비스가 그려요
/// (`android/app/src/main/kotlin/com/topper/dongjeon/floating/FloatingService.kt`).
/// 여기서는 켜기·끄기, 권한, 메뉴로 앱을 열었을 때의 동작만 다뤄요.
class FloatingButton extends ChangeNotifier {
  FloatingButton({MethodChannel? channel, bool? supported})
    : _channel = channel ?? const MethodChannel('dongjeon/floating'),
      _supported =
          supported ??
          (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  /// 앱 전체에서 하나를 써요.
  static final instance = FloatingButton();

  /// 메뉴의 "정보" 버튼으로 앱을 열었을 때 (사용 안내)
  static const actionGuide = 'guide';

  /// 메뉴의 "더보기" 버튼, 알림을 눌러 앱을 열었을 때
  static const actionOpen = 'open';

  final MethodChannel _channel;
  bool _supported;

  /// Android 앱에서만 true. 웹·테스트처럼 네이티브가 없으면 false로 바뀌어요.
  bool get isSupported => _supported;

  bool _running = false;

  /// 지금 떠 있는지
  bool get isRunning => _running;

  final _actions = StreamController<String>.broadcast();

  /// 플로팅 메뉴로 앱을 열었을 때의 동작 ([actionGuide], [actionOpen])
  Stream<String> get actions => _actions.stream;

  bool _initialized = false;

  /// 앱을 시작할 때 한 번 불러요. 이미 떠 있는지, 메뉴로 앱을 열었는지 가져와요.
  Future<void> init() async {
    if (!_supported || _initialized) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onRunningChanged':
          _setRunning(call.arguments == true);
        case 'onAction':
          if (call.arguments is String) _actions.add(call.arguments as String);
      }
    });
    await refresh();
    final action = await _call<String>('takeLaunchAction');
    if (action != null) _actions.add(action);
  }

  /// 앱으로 돌아왔을 때 다시 확인해요 (알림에서 껐을 수도 있어요).
  Future<void> refresh() async {
    _setRunning(await _call<bool>('isRunning') ?? false);
  }

  /// "다른 앱 위에 표시" 권한이 있는지
  Future<bool> hasPermission() async =>
      await _call<bool>('hasPermission') ?? false;

  /// 권한 설정 화면을 열어요. 돌아오면 [hasPermission]으로 다시 확인해요.
  Future<void> openPermissionSettings() =>
      _call<void>('openPermissionSettings');

  /// 권한이 없으면 false
  Future<bool> start() async {
    final ok = await _call<bool>('start') ?? false;
    if (ok) _setRunning(true);
    return ok;
  }

  Future<void> stop() async {
    await _call<void>('stop');
    _setRunning(false);
  }

  void _setRunning(bool value) {
    if (_running == value) return;
    _running = value;
    notifyListeners();
  }

  Future<T?> _call<T>(String method) async {
    if (!_supported) return null;
    try {
      return await _channel.invokeMethod<T>(method);
    } on MissingPluginException {
      // 네이티브가 없는 환경 (위젯 테스트 등)
      _supported = false;
      notifyListeners();
      return null;
    }
  }

  @override
  void dispose() {
    _actions.close();
    super.dispose();
  }
}
