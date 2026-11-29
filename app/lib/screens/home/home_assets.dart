/// 홈 화면에서만 쓰는 Figma 에셋
abstract final class HomeAssets {
  static const _dir = 'assets/home';

  /// 문구까지 그려진 상단 배너 (804×452, 2배)
  static const banner = '$_dir/banner.png';

  static const folderUpload = '$_dir/folder_upload.svg';
  static const check = '$_dir/check.svg';

  /// 오른쪽을 향한 모양이라 돌려서 위·아래로 써요.
  static const chevron = '$_dir/chevron.svg';

  static const signalDots = '$_dir/signal_dots.svg';

  static const all = [banner, folderUpload, check, chevron, signalDots];
}
