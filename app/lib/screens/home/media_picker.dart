import 'package:image_picker/image_picker.dart';

import '../../api/analysis_input.dart';
import 'picked_copy_stub.dart' if (dart.library.io) 'picked_copy_io.dart';

/// 갤러리에서 사진·영상을 골라요. 취소하면 빈 목록이에요.
typedef PickMedia = Future<List<UploadFile>> Function();

Future<List<UploadFile>> pickMediaFromGallery() async {
  final picked = await ImagePicker().pickMultipleMedia();
  final files = <UploadFile>[];
  try {
    for (final file in picked) {
      files.add(
        UploadFile(
          bytes: await file.readAsBytes(),
          filename: file.name,
          mimeType: file.mimeType,
        ),
      );
    }
  } finally {
    // 캡처·영상은 기기에 남기지 않아요. 읽다가 실패해도 사본은 지워요.
    for (final file in picked) {
      await discardPickedCopy(file.path);
    }
  }
  return files;
}
