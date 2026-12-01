import 'package:flutter/material.dart';

import '../../floating/floating_button.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_metrics.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_primary_button.dart';
import '../../widgets/app_toggle.dart';

/// 홈의 "떠 있는 동전 버튼" 켜기·끄기 (T26). Android 앱에서만 보여요.
///
/// Figma에 없는 카드라 홈의 검사 입력 카드와 같은 모양으로 만들었어요 (docs/design-map.md 확인 목록).
class FloatingCard extends StatefulWidget {
  const FloatingCard({super.key, this.floating});

  /// 테스트에서 바꿔 끼워요. 비우면 [FloatingButton.instance]
  final FloatingButton? floating;

  @override
  State<FloatingCard> createState() => _FloatingCardState();
}

class _FloatingCardState extends State<FloatingCard>
    with WidgetsBindingObserver {
  FloatingButton get _floating => widget.floating ?? FloatingButton.instance;

  /// 권한 설정에 다녀오는 중. 돌아왔을 때 권한이 생겼으면 바로 켜요.
  bool _waitingPermission = false;

  /// 네이티브와 한 번 연결해 본 뒤에 보여요 (위젯 테스트처럼 네이티브가 없으면 계속 숨김).
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _floating.addListener(_onChanged);
    _floating.refresh().then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _floating.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _floating.refresh();
    if (_waitingPermission) {
      _waitingPermission = false;
      _turnOnIfAllowed();
    }
  }

  Future<void> _turnOnIfAllowed() async {
    if (await _floating.hasPermission()) await _floating.start();
  }

  Future<void> _toggle(bool on) async {
    if (!on) return _floating.stop();
    if (await _floating.hasPermission()) {
      await _floating.start();
      return;
    }
    if (!mounted) return;
    final go = await showAppBottomSheet<bool>(
      context,
      builder: (_) => const FloatingPermissionSheet(),
    );
    if (go == true) {
      _waitingPermission = true;
      await _floating.openPermissionSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready || !_floating.isSupported) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.l),
      padding: const EdgeInsets.all(AppSpacing.screen),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '떠 있는 동전 버튼',
                  style: AppText.of(
                    16,
                    weight: AppText.semiBold,
                    color: AppColors.inputTitle,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '다른 앱 가입 화면 위에 버튼을 띄워서 바로 검사해요',
                  style: AppText.of(13, color: AppColors.textBody),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.l),
          Semantics(
            label: '떠 있는 동전 버튼',
            child: AppToggle(value: _floating.isRunning, onChanged: _toggle),
          ),
        ],
      ),
    );
  }
}

/// "다른 앱 위에 표시" 권한 안내. 설정을 열려면 true를 돌려줘요.
class FloatingPermissionSheet extends StatelessWidget {
  const FloatingPermissionSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '다른 앱 위에 표시 권한이 필요해요',
          style: AppText.of(20, weight: AppText.bold),
        ),
        const SizedBox(height: AppSpacing.l),
        Text(
          '가입하려는 앱 위에 동전 버튼을 띄우려면 이 권한이 있어야 해요.\n'
          '설정에서 「동전」을 찾아 "다른 앱 위에 표시"를 켜 주세요.',
          style: AppText.of(15, color: AppColors.textDesc),
        ),
        const SizedBox(height: AppSpacing.m),
        Text(
          '버튼은 화면을 보기만 하고, 누르기 전에는 아무것도 저장하거나 보내지 않아요.',
          style: AppText.of(13, color: AppColors.textMuted),
        ),
        const SizedBox(height: AppSpacing.xxl),
        AppPrimaryButton(
          label: '설정 열기',
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}

/// 플로팅 메뉴의 정보(i) 버튼으로 열리는 사용 안내 (가정: docs/design-map.md 확인 목록)
class FloatingGuideSheet extends StatelessWidget {
  const FloatingGuideSheet({super.key});

  static const _steps = [
    '가입하려는 앱의 약관·동의 화면에서 동전 버튼을 눌러요.',
    '캡처를 누르면 지금 화면을 찍어서 바로 검사해요. 긴 약관은 녹화로 스크롤하며 찍어요.',
    '버튼은 끌어서 옮길 수 있어요. 아래 X에 놓으면 꺼져요.',
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('동전 버튼 사용법', style: AppText.of(20, weight: AppText.bold)),
        const SizedBox(height: AppSpacing.xl),
        for (final (i, step) in _steps.indexed) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.numberBadge,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${i + 1}',
                  style: AppText.of(
                    13,
                    weight: AppText.semiBold,
                    color: AppColors.main,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.ml),
              Expanded(
                child: Text(
                  step,
                  style: AppText.of(15, color: AppColors.textDesc),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.l),
        ],
        const SizedBox(height: AppSpacing.s),
        Text(
          '캡처하기 전에 이름·전화번호 같은 개인정보는 가려 주세요.',
          style: AppText.of(13, color: AppColors.textMuted),
        ),
      ],
    );
  }
}
