/// 홈 입력 검사. 문구는 화면에 그대로 보여줘요.
library;

import '../../api/analysis_input.dart';

const _imageTypes = {'image/png', 'image/jpeg', 'image/webp', 'image/gif'};
const _videoTypes = {'video/mp4', 'video/quicktime', 'video/webm'};

bool isVideoFile(UploadFile file) =>
    _videoTypes.contains(file.resolvedMimeType);

/// 웹에서 영상을 골랐을 때. 장면 고르기가 안드로이드에서만 돼요 (T31).
const videoNotOnWeb = '웹에서는 영상을 넣을 수 없어요.\n캡처한 사진으로 올려 주세요.';

/// 파일마다 안내 문구 (Figma `272:13418`). 문제가 있는 파일은 목록에 빨갛게 남기고 검사에는 보내지 않아요.
const unsupportedFile = '이 형식은 올릴 수 없어요.\n사진이나 영상 파일로 올려 주세요.';
const emptyFile = '내용이 없는 파일이에요.\n다시 골라 주세요.';
const videoWithOthers = '영상은 한 개만, 사진과 따로 검사해요.\n이 영상만 따로 올려 주세요.';
const tooManyImages =
    '한 번에 ${ImagesInput.maxImages}장까지 검사해요.\n나머지는 따로 검사해 주세요.';

/// [files]와 같은 순서로, 파일마다 문제가 있으면 안내 문구, 없으면 null.
/// [allowVideo]가 false면(웹) 영상을 받지 않아요.
List<String?> fileProblems(List<UploadFile> files, {bool allowVideo = true}) {
  final problems = <String?>[
    for (final f in files)
      if (f.bytes.isEmpty)
        emptyFile
      else if (isVideoFile(f))
        allowVideo ? null : videoNotOnWeb
      else if (!_imageTypes.contains(f.resolvedMimeType))
        unsupportedFile
      else
        null,
  ];
  // 영상은 혼자만 검사할 수 있어요. 사진이 있으면 영상을 모두, 영상만 여러 개면 첫 번째만 남겨요.
  final ok = [
    for (var i = 0; i < files.length; i++)
      if (problems[i] == null) i,
  ];
  final videos = [
    for (final i in ok)
      if (isVideoFile(files[i])) i,
  ];
  final hasImages = ok.length > videos.length;
  for (final (n, i) in videos.indexed) {
    if (hasImages || n > 0) problems[i] = videoWithOthers;
  }
  var images = 0;
  for (final i in ok) {
    if (problems[i] != null || isVideoFile(files[i])) continue;
    if (++images > ImagesInput.maxImages) problems[i] = tooManyImages;
  }
  return problems;
}

/// [fileProblems]가 null인 파일만 골라요.
List<UploadFile> validFiles(List<UploadFile> files, {bool allowVideo = true}) {
  final problems = fileProblems(files, allowVideo: allowVideo);
  return [
    for (var i = 0; i < files.length; i++)
      if (problems[i] == null) files[i],
  ];
}

/// [validFiles]로 고른 비어 있지 않은 목록을 분석 입력으로 바꿔요.
FileInput toFileInput(List<UploadFile> files) => isVideoFile(files.first)
    ? VideoInput(files.first)
    : ImagesInput(List.unmodifiable(files));

/// 파일 크기 글자: 340KB, 1.2MB
String fileSizeLabel(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).ceil()}KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
}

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
