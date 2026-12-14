import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/analysis_service.dart';
import '../floating/capture_check_screen.dart';
import '../floating/floating_button.dart';
import '../floating/frame_select.dart';
import '../floating/record_frames.dart';
import '../floating/record_preview_screen.dart';
import '../widgets/app_bottom_sheet.dart';
import '../widgets/app_gnb.dart';
import 'analysis/analysis_screen.dart';
import 'analysis/result_screen.dart';
import 'explore_screen.dart';
import 'history_screen.dart';
import 'home/floating_card.dart';
import 'home/inspect_request.dart';
import 'home_screen.dart';

/// 다른 화면이 "둘러보기"를 열어 달라고 할 때 쓰는 신호 (비교 탭 T23의 "다른 쇼핑 앱과 비교해 보기").
class ExploreRequest {
  const ExploreRequest(this.category);

  /// null이면 "전체"
  final AppCategory? category;
}

final exploreRequests = ValueNotifier<ExploreRequest?>(null);

/// 결과 화면 등 위에 쌓인 화면을 닫고 둘러보기 탭을 열어요. [category]가 있으면 그 칩을 골라 둬요.
void openExplore(BuildContext context, {AppCategory? category}) {
  exploreRequests.value = ExploreRequest(category);
  Navigator.of(context).popUntil((route) => route.isFirst);
}

/// 화면이 닫혀 메인으로 돌아온 것을 알아채려고 앱에 달아요 (플로팅 캡처 T30).
final appRouteObserver = RouteObserver<ModalRoute<void>>();

/// GNB + 탭 3개. 탭을 옮겨도 각 화면의 상태는 유지돼요.
class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    this.initialTab = AppTab.home,
    this.floating,
    this.createService = AnalysisService.fromConfig,
    this.loadRecording,
  });

  final AppTab initialTab;

  /// 테스트에서 바꿔 끼워요. 비우면 [FloatingButton.instance]
  final FloatingButton? floating;

  /// 플로팅 캡처를 분석할 때 써요.
  final AnalysisService Function() createService;

  /// 녹화에서 장면 고르기 (T30). 비우면 [loadRecordingFrames]
  final LoadRecording? loadRecording;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with RouteAware {
  late AppTab _tab = widget.initialTab;
  StreamSubscription<FloatingAction>? _floatingActions;

  FloatingButton get _floating => widget.floating ?? FloatingButton.instance;

  /// 플로팅 캡처를 분석하는 중. 결과를 닫고 돌아오면 가입하던 앱으로 보내요.
  bool _returnToCaller = false;

  /// "+ 한 장 더"로 모아 둔 캡처 (가린 뒤). 다음 캡처와 함께 확인 화면에 보여줘요.
  /// 메모리에만 있고, 검사하거나 확인 화면을 닫으면 비워요.
  List<Uint8List> _pendingCaptures = const [];

  @override
  void initState() {
    super.initState();
    exploreRequests.addListener(_onExploreRequest);
    inspectRequests.addListener(_onInspectRequest);
    // 플로팅 메뉴(T26)·캡처(T30)로 앱을 열었을 때
    _floatingActions = _floating.actions.listen(_onFloatingAction);
    _floating.init();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) appRouteObserver.subscribe(this, route);
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    exploreRequests.removeListener(_onExploreRequest);
    inspectRequests.removeListener(_onInspectRequest);
    _floatingActions?.cancel();
    super.dispose();
  }

  void _onFloatingAction(FloatingAction action) {
    if (!mounted) return;
    switch (action.action) {
      case FloatingButton.actionGuide:
        Navigator.of(context).popUntil((route) => route.isFirst);
        _select(AppTab.home);
        showAppBottomSheet<void>(
          context,
          builder: (_) => const FloatingGuideSheet(),
        );
      case FloatingButton.actionCapture:
        if (action.path != null) _analyzeCapture(action.path!);
      case FloatingButton.actionRecord:
        if (action.path != null) _analyzeRecording(action.path!);
    }
  }

  /// 캡처 → 확인(가리기, T46) → 분석(로딩) → 결과 → 기록 저장 (T30). 결과를 닫으면 가입하던 앱으로 돌아가요.
  Future<void> _analyzeCapture(String path) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // 파일은 읽자마자 지워요. 이후로는 메모리에만 있어요.
    final bytes = await _floating.readCapture(path);
    if (!mounted) return;
    _returnToCaller = false;
    navigator.popUntil((route) => route.isFirst);
    _select(AppTab.home);
    if (bytes == null || bytes.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('캡처를 불러오지 못했어요. 다시 찍어 주세요.')),
      );
      return;
    }
    final images = [..._pendingCaptures, bytes];
    _pendingCaptures = const [];
    final decision = await navigator.push<CaptureDecision>(
      MaterialPageRoute(builder: (_) => CaptureCheckScreen(images: images)),
    );
    if (!mounted) return;
    switch (decision) {
      case null:
        // 닫으면 모아 둔 캡처도 버리고 앱에 머물러요.
        break;
      case AnalyzeCaptures(:final images):
        _afterPreview(navigator, true, images, 'capture');
      case AddCapture(:final images) || RetakeCapture(:final images):
        _pendingCaptures = images;
        _floating.moveToBack();
    }
  }

  /// 녹화 → 장면 고르기 → 확인 → 분석 → 결과 (T30). 캡처와 같은 흐름이고, 장면 여러 장을 images로 보내요.
  Future<void> _analyzeRecording(String path) async {
    final navigator = Navigator.of(context);
    _returnToCaller = false;
    navigator.popUntil((route) => route.isFirst);
    _select(AppTab.home);
    // 영상은 장면을 꺼낸 뒤(또는 실패하면) 네이티브가 지워요.
    final frames =
        (widget.loadRecording ??
        (p) => loadRecordingFrames(p, floating: _floating))(path);
    final decision = await navigator.push<CaptureDecision>(
      MaterialPageRoute(builder: (_) => RecordPreviewScreen(frames: frames)),
    );
    if (!mounted) return;
    switch (decision) {
      case null:
        break;
      case RetakeCapture() || AddCapture():
        _floating.moveToBack();
      case AnalyzeCaptures(:final images):
        final picked = await frames;
        _afterPreview(
          navigator,
          true,
          images,
          'record',
          notice: picked != null && picked.truncated
              ? ResultScreen.framesNotice(FrameSelect.maxFrames)
              : null,
        );
    }
  }

  /// 확인 화면에서 고른 대로: 검사하기(true) → 분석, 다시 찍기(false) → 가입하던 앱으로, 뒤로(null) → 앱에 머묾
  void _afterPreview(
    NavigatorState navigator,
    bool? analyze,
    List<Uint8List> images,
    String name, {
    String? notice,
  }) {
    if (!mounted || analyze == null) return;
    if (!analyze) {
      _floating.moveToBack();
      return;
    }
    _returnToCaller = true;
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => AnalysisScreen(
          input: ImagesInput([
            for (final (i, bytes) in images.indexed)
              UploadFile(
                bytes: bytes,
                filename: images.length == 1
                    ? '$name.png'
                    : '${name}_${(i + 1).toString().padLeft(2, '0')}.png',
                mimeType: 'image/png',
              ),
          ]),
          service: widget.createService(),
          notice: notice,
        ),
      ),
    );
  }

  /// 위의 화면(결과·로딩 에러)이 닫혀 메인이 다시 보일 때
  @override
  void didPopNext() {
    if (!_returnToCaller) return;
    _returnToCaller = false;
    // 결과에서 "다른 앱과 비교해 보기"로 둘러보기를 연 경우에는 앱에 머물러요.
    if (_tab == AppTab.home) _floating.moveToBack();
  }

  void _onExploreRequest() {
    if (exploreRequests.value != null) _select(AppTab.explore);
  }

  void _onInspectRequest() {
    if (inspectRequests.value == null) return;
    // 홈에서 다시 넣으려는 것이라 가입하던 앱으로 보내지 않아요.
    _returnToCaller = false;
    _select(AppTab.home);
  }

  void _select(AppTab tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: PopScope(
        // 기록·둘러보기에서 뒤로가기를 누르면 먼저 홈으로 가요.
        canPop: _tab == AppTab.home,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _select(AppTab.home);
        },
        child: Scaffold(
          body: Column(
            children: [
              AppGnb(current: _tab, onSelect: _select),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: IndexedStack(
                    index: _tab.index,
                    // AppTab 순서와 같아야 해요.
                    children: [
                      const HomeScreen(),
                      HistoryScreen(),
                      const ExploreScreen(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
