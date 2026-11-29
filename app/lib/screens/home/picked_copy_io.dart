import 'dart:io';

/// Android의 이미지 선택 도구는 고른 파일을 앱 캐시에 복사해요. 그 사본을 지워요.
///
/// 다른 플랫폼에서는 경로가 사용자의 원본일 수 있어서 아무것도 지우지 않아요.
Future<void> discardPickedCopy(String path) async {
  if (!Platform.isAndroid || !path.contains('/cache/')) return;
  try {
    await File(path).delete();
  } on FileSystemException {
    // 이미 없으면 괜찮아요.
  }
}
