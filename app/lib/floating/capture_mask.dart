import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

/// 손가락으로 칠한 한 획. 좌표는 원본 이미지의 픽셀 기준이에요.
class MaskStroke {
  MaskStroke({required this.width, List<Offset>? points})
    : points = points ?? [];

  /// 획 굵기 (이미지 픽셀)
  final double width;
  final List<Offset> points;
}

/// 가리는 색 (Figma `269:6330`)
const maskColor = Color(0xFF3A3A3A);

/// [canvas]에 획을 그려요. 화면 미리보기와 PNG 만들기가 같이 써요.
void paintMaskStrokes(Canvas canvas, List<MaskStroke> strokes) {
  for (final stroke in strokes) {
    final paint = Paint()
      ..color = maskColor
      ..strokeWidth = stroke.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (stroke.points.length == 1) {
      canvas.drawCircle(
        stroke.points.single,
        stroke.width / 2,
        paint..style = PaintingStyle.fill,
      );
      continue;
    }
    final path = Path()..moveTo(stroke.points.first.dx, stroke.points.first.dy);
    for (final p in stroke.points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, paint);
  }
}

/// 캡처 PNG 위에 획을 칠한 새 PNG를 만들어요. 가린 픽셀은 원본에서 지워져서 검사에 가지 않아요.
/// 획이 없으면 원본을 그대로 돌려줘요.
Future<Uint8List> applyMask(Uint8List png, List<MaskStroke> strokes) async {
  if (strokes.isEmpty) return png;
  final codec = await ui.instantiateImageCodec(png);
  final source = (await codec.getNextFrame()).image;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawImage(source, Offset.zero, Paint());
  paintMaskStrokes(canvas, strokes);
  final masked = await recorder.endRecording().toImage(
    source.width,
    source.height,
  );
  final data = await masked.toByteData(format: ui.ImageByteFormat.png);
  source.dispose();
  masked.dispose();
  codec.dispose();
  if (data == null) throw StateError('가린 캡처를 만들지 못했어요');
  return data.buffer.asUint8List();
}

/// 이미지 크기 (픽셀)
Future<Size> imageSize(Uint8List png) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(png);
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
  final size = Size(descriptor.width.toDouble(), descriptor.height.toDouble());
  descriptor.dispose();
  buffer.dispose();
  return size;
}
