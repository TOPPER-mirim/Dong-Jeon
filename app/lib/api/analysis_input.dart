import 'dart:typed_data';

import 'analysis_result.dart';

/// 분석할 입력. 캡처·영상·URL·텍스트 중 하나예요 (`docs/api.md` 1-3).
sealed class AnalysisInput {
  const AnalysisInput({this.appName});

  /// 사용자가 아는 앱 이름 (선택)
  final String? appName;

  SourceType get sourceType;

  bool get isEmpty;
}

/// 올릴 파일 하나.
///
/// 웹에서도 쓸 수 있게 경로 대신 바이트를 받아요. 파일은 저장하지 않아요.
class UploadFile {
  const UploadFile({
    required this.bytes,
    required this.filename,
    this.mimeType,
  });

  final Uint8List bytes;
  final String filename;

  /// 비워 두면 파일 이름의 확장자로 정해요.
  final String? mimeType;

  String get resolvedMimeType =>
      mimeType ??
      _mimeTypes[filename.split('.').last.toLowerCase()] ??
      'application/octet-stream';

  static const _mimeTypes = {
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
    'webm': 'video/webm',
  };
}

/// 파일을 먼저 올린 다음에 분석하는 입력
sealed class FileInput extends AnalysisInput {
  const FileInput({super.appName});

  /// 올리는 순서대로
  List<UploadFile> get files;

  @override
  bool get isEmpty => files.isEmpty || files.any((f) => f.bytes.isEmpty);
}

/// 캡처 이미지. 여러 장을 넣어도 결과는 하나예요.
final class ImagesInput extends FileInput {
  const ImagesInput(this.images, {super.appName});

  /// 한 번에 넣을 수 있는 장수 (`docs/api.md` 1-3, 임시값)
  static const maxImages = 10;

  /// 화면 위→아래 순서
  final List<UploadFile> images;

  @override
  List<UploadFile> get files => images;

  @override
  SourceType get sourceType => SourceType.image;
}

/// 화면 녹화 영상
final class VideoInput extends FileInput {
  const VideoInput(this.video, {super.appName});

  final UploadFile video;

  @override
  List<UploadFile> get files => [video];

  @override
  SourceType get sourceType => SourceType.video;
}

final class UrlInput extends AnalysisInput {
  const UrlInput(this.url, {super.appName});

  final String url;

  @override
  SourceType get sourceType => SourceType.url;

  @override
  bool get isEmpty => url.trim().isEmpty;
}

final class PastedTextInput extends AnalysisInput {
  const PastedTextInput(this.text, {super.appName});

  final String text;

  @override
  SourceType get sourceType => SourceType.text;

  @override
  bool get isEmpty => text.trim().isEmpty;
}
