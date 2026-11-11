import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../models/app_settings.dart';
import '../utils/date_format.dart';

class PhotoPipelineResult {
  final String photoPath;
  final String thumbPath;

  const PhotoPipelineResult({
    required this.photoPath,
    required this.thumbPath,
  });
}

class PhotoPipeline {
  /// Processes a captured raw photo:
  /// 1. Decodes and resizes (max dimension 960/1280/1600 based on PhotoQuality)
  /// 2. Burns Vietnamese diacritic watermark via dart:ui Canvas & TextPainter
  /// 3. Compresses to JPEG with stripped EXIF GPS data
  /// 4. Saves full photo to documents/photos/`id`.jpg and 240px thumbnail to documents/thumbs/`id`.jpg
  /// 5. Deletes original camera raw file
  static Future<PhotoPipelineResult> processPhoto({
    required String rawImagePath,
    required int takenAtUtcMs,
    String? address,
    double? lat,
    double? lng,
    PhotoQuality quality = PhotoQuality.balanced,
  }) async {
    final rawFile = File(rawImagePath);
    if (!rawFile.existsSync()) {
      throw Exception('Raw image file does not exist: $rawImagePath');
    }

    final rawBytes = await rawFile.readAsBytes();

    // 1. Decode image dimensions & resize to max dimension
    final maxDim = quality.maxDimension;
    final codec = await ui.instantiateImageCodec(
      rawBytes,
      targetWidth: null,
      targetHeight: null,
    );
    final frameInfo = await codec.getNextFrame();
    final originalImage = frameInfo.image;

    int targetWidth = originalImage.width;
    int targetHeight = originalImage.height;

    if (targetWidth > maxDim || targetHeight > maxDim) {
      if (targetWidth >= targetHeight) {
        targetHeight = (targetHeight * maxDim / targetWidth).round();
        targetWidth = maxDim;
      } else {
        targetWidth = (targetWidth * maxDim / targetHeight).round();
        targetHeight = maxDim;
      }
    }

    // 2. Burn watermark using dart:ui Canvas and TextPainter (Permanently drawn onto pixels - Part 3.3 & T6 c)
    final watermarkedImage = await createWatermarkedImage(
      originalImage: originalImage,
      takenAtUtcMs: takenAtUtcMs,
      address: address,
      lat: lat,
      lng: lng,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );

    final byteData = await watermarkedImage.toByteData(format: ui.ImageByteFormat.png);
    final watermarkedPngBytes = byteData!.buffer.asUint8List();

    // 3. Compress to JPEG with flutter_image_compress (strips EXIF metadata per 3.3)
    final compressedBytes = await FlutterImageCompress.compressWithList(
      watermarkedPngBytes,
      quality: quality.jpegQuality,
      format: CompressFormat.jpeg,
      keepExif: false, // Strips EXIF GPS data
    );

    // 4. Save to app documents dir: photos/<uuid>.jpg and thumbs/<uuid>.jpg
    final docsDir = await getApplicationDocumentsDirectory();
    final photosDir = Directory(p.join(docsDir.path, 'photos'));
    final thumbsDir = Directory(p.join(docsDir.path, 'thumbs'));

    if (!photosDir.existsSync()) photosDir.createSync(recursive: true);
    if (!thumbsDir.existsSync()) thumbsDir.createSync(recursive: true);

    final fileId = const Uuid().v4();
    final photoPath = p.join(photosDir.path, '$fileId.jpg');
    final thumbPath = p.join(thumbsDir.path, '$fileId.jpg');

    await File(photoPath).writeAsBytes(compressedBytes);

    // Generate 240px thumbnail
    final thumbBytes = await FlutterImageCompress.compressWithList(
      compressedBytes,
      minWidth: 240,
      minHeight: 240,
      quality: 70,
      format: CompressFormat.jpeg,
      keepExif: false,
    );
    await File(thumbPath).writeAsBytes(thumbBytes);

    // 5. Delete original temp camera file
    try {
      if (rawFile.existsSync()) {
        await rawFile.delete();
      }
    } catch (e) {
      debugPrint('Failed to delete raw camera temp file: $e');
    }

    return PhotoPipelineResult(
      photoPath: photoPath,
      thumbPath: thumbPath,
    );
  }

  /// Renders and permanently burns the Vietnamese diacritic watermark into image canvas pixels (T6 c).
  static Future<ui.Image> createWatermarkedImage({
    required ui.Image originalImage,
    required int takenAtUtcMs,
    String? address,
    double? lat,
    double? lng,
    int? targetWidth,
    int? targetHeight,
  }) async {
    final w = targetWidth ?? originalImage.width;
    final h = targetHeight ?? originalImage.height;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // Draw scaled background image
    final srcRect = Rect.fromLTWH(0, 0, originalImage.width.toDouble(), originalImage.height.toDouble());
    final dstRect = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    canvas.drawImageRect(originalImage, srcRect, dstRect, Paint()..filterQuality = FilterQuality.medium);

    // Prepare watermark lines
    final line1 = AppDateFormat.formatDateTime(takenAtUtcMs);
    String line2;
    if (address != null && address.trim().isNotEmpty) {
      line2 = address.trim();
    } else if (lat != null && lng != null) {
      line2 = '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
    } else {
      line2 = 'Không có vị trí';
    }

    // Font size ~3.2% of image width
    final fontSize = w * 0.032;
    final padding = w * 0.04;

    const shadow = Shadow(
      color: Color(0xD9000000),
      offset: Offset(2, 2),
      blurRadius: 4,
    );

    final textSpan = TextSpan(
      children: [
        TextSpan(
          text: '$line1\n',
          style: TextStyle(
            color: Colors.white,
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            fontFamily: 'BeVietnamPro',
            shadows: const [shadow],
          ),
        ),
        TextSpan(
          text: line2,
          style: TextStyle(
            color: Colors.white,
            fontSize: fontSize * 0.9,
            fontWeight: FontWeight.w400,
            fontFamily: 'BeVietnamPro',
            shadows: const [shadow],
          ),
        ),
      ],
    );

    final textPainter = TextPainter(
      text: textSpan,
      textAlign: TextAlign.left,
      textDirection: TextDirection.ltr,
      maxLines: 3,
    );
    textPainter.layout(maxWidth: w - (padding * 2));

    final textOffset = Offset(
      padding,
      h - textPainter.height - padding,
    );
    textPainter.paint(canvas, textOffset);

    final picture = recorder.endRecording();
    return picture.toImage(w, h);
  }
}

