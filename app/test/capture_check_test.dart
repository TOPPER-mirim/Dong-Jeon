import 'dart:ui' as ui;

import 'package:dongjeon/floating/capture_check_screen.dart';
import 'package:dongjeon/floating/capture_mask.dart';
import 'package:dongjeon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 흰 [width]×[height] PNG
Future<Uint8List> _whitePng(int width, int height) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFFFFFFFF),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

Future<Color> _pixel(Uint8List png, int x, int y) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  final data = (await image.toByteData())!;
  final i = (y * image.width + x) * 4;
  return Color.fromARGB(
    data.getUint8(i + 3),
    data.getUint8(i),
    data.getUint8(i + 1),
    data.getUint8(i + 2),
  );
}

void main() {
  testWidgets('칠한 곳은 캡처에서 지워지고, 안 칠한 곳은 그대로예요', (tester) async {
    await tester.runAsync(() async {
      final png = await _whitePng(100, 200);
      expect(await applyMask(png, []), same(png), reason: '안 칠하면 원본 그대로');
      final masked = await applyMask(png, [
        MaskStroke(
          width: 20,
          points: [const Offset(10, 50), const Offset(90, 50)],
        ),
      ]);
      expect(await imageSize(masked), const Size(100, 200));
      expect(await _pixel(masked, 50, 50), maskColor);
      expect(await _pixel(masked, 50, 150), const Color(0xFFFFFFFF));
    });
  });

  testWidgets('화면에서 칠하고 되돌리고, 검사 시작하면 가린 캡처를 돌려줘요', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final png = (await tester.runAsync(() => _whitePng(250, 500)))!;
    CaptureDecision? decision;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              decision = await Navigator.of(context).push<CaptureDecision>(
                MaterialPageRoute(
                  builder: (_) => CaptureCheckScreen(images: [png]),
                ),
              );
            },
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    // 이미지 크기를 읽을 때까지 기다려요.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();

    final undo = find.widgetWithText(
      OutlinedButton,
      CaptureCheckScreen.undoLabel,
    );
    expect(tester.widget<OutlinedButton>(undo).onPressed, isNull);
    final preview = find.byKey(const ValueKey('capture-0'));
    await tester.dragFrom(tester.getCenter(preview), const Offset(60, 0));
    await tester.pump();
    expect(tester.widget<OutlinedButton>(undo).onPressed, isNotNull);
    await tester.tap(undo);
    await tester.pump();
    expect(tester.widget<OutlinedButton>(undo).onPressed, isNull);

    await tester.dragFrom(tester.getCenter(preview), const Offset(60, 0));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text(CaptureCheckScreen.analyzeLabel));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();
    expect(decision, isA<AnalyzeCaptures>());
    final masked = decision!.images.single;
    expect(masked, isNot(same(png)));
    final box = tester.runAsync(() => imageSize(masked));
    expect(await box, const Size(250, 500));
  });

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(360, 640), 1.5),
  ]) {
    testWidgets('${size.width.toInt()} 폭, 글자 $scale배에서도 깨지지 않아요', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final png = (await tester.runAsync(() => _whitePng(100, 200)))!;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: CaptureCheckScreen(images: [png, png]),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('2/2'), findsOneWidget);
      // 닫기는 왼쪽 끝, 몇 번째 장은 오른쪽 끝에 있어요.
      expect(tester.getCenter(find.byTooltip('닫기')).dx, lessThan(60));
      expect(
        tester.getCenter(find.text('2/2')).dx,
        greaterThan(size.width - 60),
      );
    });
  }
}
