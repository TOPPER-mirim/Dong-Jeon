/// 홈 입력 검사. 문구는 화면에 그대로 보여줘요.
library;

import '../../api/analysis_input.dart';

const _imageTypes = {'image/png', 'image/jpeg', 'image/webp', 'image/gif'};
const _videoTypes = {'video/mp4', 'video/quicktime', 'video/webm'};

bool isVideoFile(UploadFile file) =>
    _videoTypes.contains(file.resolvedMimeType);

/// 웹에서 영상을 골랐을 때. 장면 고르기가 안드로이드에서만 돼요 (T31).
const videoNotOnWeb = '웹에서는 영상을 넣을 수 없어요. 약관 화면을 캡처한 사진으로 넣어 주세요.';

/// 고른 파일 묶음에 문제가 있으면 안내 문구, 없으면 null.
/// [allowVideo]가 false면(웹) 영상을 받지 않아요.
String? checkFiles(List<UploadFile> files, {bool allowVideo = true}) {
  if (!allowVideo && files.any(isVideoFile)) return videoNotOnWeb;
  if (files.any(
    (f) => !isVideoFile(f) && !_imageTypes.contains(f.resolvedMimeType),
  )) {
    return '사진은 PNG·JPG·WEBP·GIF, 영상은 MP4·MOV·WEBM만 넣을 수 있어요.';
  }
  if (files.any((f) => f.bytes.isEmpty)) {
    return '내용이 없는 파일이 있어요. 다시 골라 주세요.';
  }
  if (files.any(isVideoFile) && files.length > 1) {
    return '영상은 1개만 넣을 수 있어요. 사진과 같이 넣을 수 없어요.';
  }
  if (files.length > ImagesInput.maxImages) {
    return '캡처는 ${ImagesInput.maxImages}장까지 넣을 수 있어요.';
  }
  return null;
}

/// [checkFiles]를 통과한 비어 있지 않은 목록을 분석 입력으로 바꿔요.
FileInput toFileInput(List<UploadFile> files) => isVideoFile(files.first)
    ? VideoInput(files.first)
    : ImagesInput(List.unmodifiable(files));

/// 처리방침 링크로 쓸 수 있으면 정리한 주소, 아니면 null.
///
/// `http://`, `https://`를 안 적으면 `https://`를 붙여요.
String? normalizeUrl(String input) {
  final text = input.trim();
  if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
  final withScheme = text.contains('://') ? text : 'https://$text';
  final uri = Uri.tryParse(withScheme);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }
  // `@` 앞부분이 있는 주소는 다른 사이트처럼 보이게 속일 수 있어요.
  if (uri.userInfo.isNotEmpty) return null;
  // 도메인은 점으로 나뉜 두 부분 이상이어야 해요. (한글 도메인은 %로 바뀌어요)
  final labels = uri.host.split('.');
  if (labels.length < 2 || labels.any((label) => label.isEmpty)) return null;
  return withScheme;
}
