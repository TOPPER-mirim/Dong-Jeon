import 'dart:typed_data';

import 'analysis_result.dart';

/// 분석할 입력. 파일·URL·텍스트 중 하나예요 (`docs/api.md` 1-3).
sealed class AnalysisInput {
  const AnalysisInput({this.appName});

  /// 사용자가 아는 앱 이름 (선택)
  final String? appName;

  SourceType get sourceType;

  bool get isEmpty;
}

/// 먼저 올린 다음에 분석하는 파일 입력.
///
/// 웹에서도 쓸 수 있게 경로 대신 바이트를 받아요. 파일은 저장하지 않아요.
sealed class FileInput extends AnalysisInput {
  const FileInput({
    required this.bytes,
    required this.filename,
    this.mimeType,
    super.appName,
  });

  final Uint8List bytes;
  final String filename;

  /// 비워 두면 파일 이름의 확장자로 정해요.
  final String? mimeType;

  @override
  bool get isEmpty => bytes.isEmpty;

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

final class ImageInput extends FileInput {
  const ImageInput({
    required super.bytes,
    required super.filename,
    super.mimeType,
    super.appName,
  });

  @override
  SourceType get sourceType => SourceType.image;
}

final class VideoInput extends FileInput {
  const VideoInput({
    required super.bytes,
    required super.filename,
    super.mimeType,
    super.appName,
  });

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
