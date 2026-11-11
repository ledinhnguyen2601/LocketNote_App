import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/services/photo_pipeline.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PhotoPipeline Permanent Watermark Tests (T6 c)', () {
    Future<ui.Image> createSolidImage(int width, int height, Color color) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Paint()..color = color,
      );
      final picture = recorder.endRecording();
      return picture.toImage(width, height);
    }

    test('createWatermarkedImage permanently burns watermark into bottom-left pixels', () async {
      const width = 400;
      const height = 400;
      // Solid blue background
      const baseColor = Color(0xFF0000FF);

      final original = await createSolidImage(width, height, baseColor);
      final origByteData = await original.toByteData(format: ui.ImageByteFormat.rawRgba);
      expect(origByteData, isNotNull);
      final Uint8List origBytes = origByteData!.buffer.asUint8List();

      // Apply watermark with Vietnamese address and timestamp
      const takenAtMs = 1773196800000; // 2026-03-11 00:00:00 UTC
      const address = '123 Phố Huế, Hai Bà Trưng, Hà Nội';

      final watermarked = await PhotoPipeline.createWatermarkedImage(
        originalImage: original,
        takenAtUtcMs: takenAtMs,
        address: address,
        targetWidth: width,
        targetHeight: height,
      );

      final wmByteData = await watermarked.toByteData(format: ui.ImageByteFormat.rawRgba);
      expect(wmByteData, isNotNull);
      final Uint8List wmBytes = wmByteData!.buffer.asUint8List();

      expect(wmBytes.length, equals(origBytes.length));

      // 1. Overall pixel bytes must differ (watermark is permanently in pixel buffer)
      expect(wmBytes, isNot(equals(origBytes)));

      // 2. Sample top-right quadrant (X: 300..380, Y: 20..80) - must remain unchanged blue
      int topDifferences = 0;
      for (int y = 20; y < 80; y++) {
        for (int x = 300; x < 380; x++) {
          final index = (y * width + x) * 4;
          if (origBytes[index] != wmBytes[index] ||
              origBytes[index + 1] != wmBytes[index + 1] ||
              origBytes[index + 2] != wmBytes[index + 2] ||
              origBytes[index + 3] != wmBytes[index + 3]) {
            topDifferences++;
          }
        }
      }
      expect(topDifferences, equals(0), reason: 'Top-right pixels should not be altered by watermark');

      // 3. Sample bottom-left area where watermark is rendered (X: 20..150, Y: 320..380)
      int bottomDifferences = 0;
      for (int y = 320; y < 380; y++) {
        for (int x = 20; x < 150; x++) {
          final index = (y * width + x) * 4;
          if (origBytes[index] != wmBytes[index] ||
              origBytes[index + 1] != wmBytes[index + 1] ||
              origBytes[index + 2] != wmBytes[index + 2] ||
              origBytes[index + 3] != wmBytes[index + 3]) {
            bottomDifferences++;
          }
        }
      }
      expect(
        bottomDifferences,
        greaterThan(100),
        reason: 'Bottom-left pixels must be permanently modified with text and shadow pixels',
      );
    });
  });
}

