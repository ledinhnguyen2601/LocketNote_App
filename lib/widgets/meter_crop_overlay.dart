import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';

class MeterCropOverlay extends StatefulWidget {
  final Rect initialCropRect;
  final ValueChanged<Rect> onCropRectChanged;

  const MeterCropOverlay({
    super.key,
    required this.initialCropRect,
    required this.onCropRectChanged,
  });

  @override
  State<MeterCropOverlay> createState() => _MeterCropOverlayState();
}

class _MeterCropOverlayState extends State<MeterCropOverlay> {
  late Rect _cropRect;
  Offset? _dragStartOffset;
  Rect? _dragStartCropRect;
  int _activeHandle = 0; // 0 = inside (move), 1 = TL, 2 = TR, 3 = BL, 4 = BR

  @override
  void initState() {
    super.initState();
    _cropRect = widget.initialCropRect;
  }

  @override
  void didUpdateWidget(covariant MeterCropOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialCropRect != widget.initialCropRect) {
      _cropRect = widget.initialCropRect;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;

        // Ensure cropRect is bounded within viewport
        if (_cropRect.isEmpty || _cropRect.width <= 0) {
          final defaultW = (maxW * 0.8).clamp(160.0, 360.0);
          final defaultH = (defaultW * 0.35).clamp(60.0, 140.0);
          _cropRect = Rect.fromCenter(
            center: Offset(maxW / 2, maxH / 2),
            width: defaultW,
            height: defaultH,
          );
        }

        return GestureDetector(
          onPanStart: (details) {
            final pos = details.localPosition;
            _dragStartOffset = pos;
            _dragStartCropRect = _cropRect;

            // Detect touch on corners (handles) or inside box
            const handleRadius = 24.0;
            if ((pos - _cropRect.topLeft).distance <= handleRadius) {
              _activeHandle = 1;
            } else if ((pos - _cropRect.topRight).distance <= handleRadius) {
              _activeHandle = 2;
            } else if ((pos - _cropRect.bottomLeft).distance <= handleRadius) {
              _activeHandle = 3;
            } else if ((pos - _cropRect.bottomRight).distance <= handleRadius) {
              _activeHandle = 4;
            } else if (_cropRect.contains(pos)) {
              _activeHandle = 0;
            } else {
              _activeHandle = -1;
            }
          },
          onPanUpdate: (details) {
            if (_dragStartOffset == null || _dragStartCropRect == null || _activeHandle == -1) return;

            final delta = details.localPosition - _dragStartOffset!;
            var newRect = _dragStartCropRect!;

            if (_activeHandle == 0) {
              // Move entire crop rectangle
              newRect = newRect.shift(delta);
              // Clamp within viewport
              final clampedL = newRect.left.clamp(0.0, maxW - newRect.width);
              final clampedT = newRect.top.clamp(0.0, maxH - newRect.height);
              newRect = Rect.fromLTWH(clampedL, clampedT, newRect.width, newRect.height);
            } else if (_activeHandle == 1) {
              // Top-left
              final newL = (newRect.left + delta.dx).clamp(0.0, newRect.right - 80);
              final newT = (newRect.top + delta.dy).clamp(0.0, newRect.bottom - 40);
              newRect = Rect.fromLTRB(newL, newT, newRect.right, newRect.bottom);
            } else if (_activeHandle == 2) {
              // Top-right
              final newR = (newRect.right + delta.dx).clamp(newRect.left + 80, maxW);
              final newT = (newRect.top + delta.dy).clamp(0.0, newRect.bottom - 40);
              newRect = Rect.fromLTRB(newRect.left, newT, newR, newRect.bottom);
            } else if (_activeHandle == 3) {
              // Bottom-left
              final newL = (newRect.left + delta.dx).clamp(0.0, newRect.right - 80);
              final newB = (newRect.bottom + delta.dy).clamp(newRect.top + 40, maxH);
              newRect = Rect.fromLTRB(newL, newRect.top, newRect.right, newB);
            } else if (_activeHandle == 4) {
              // Bottom-right
              final newR = (newRect.right + delta.dx).clamp(newRect.left + 80, maxW);
              final newB = (newRect.bottom + delta.dy).clamp(newRect.top + 40, maxH);
              newRect = Rect.fromLTRB(newRect.left, newRect.top, newR, newB);
            }

            setState(() {
              _cropRect = newRect;
            });
            widget.onCropRectChanged(newRect);
          },
          onPanEnd: (_) {
            _dragStartOffset = null;
            _dragStartCropRect = null;
            _activeHandle = 0;
          },
          child: CustomPaint(
            size: Size(maxW, maxH),
            painter: _CropOverlayPainter(cropRect: _cropRect),
          ),
        );
      },
    );
  }
}

class _CropOverlayPainter extends CustomPainter {
  final Rect cropRect;

  _CropOverlayPainter({required this.cropRect});

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Dimmed background outside crop box
    final bgPaint = Paint()..color = Colors.black.withValues(alpha: 0.55);
    final bgPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRRect(RRect.fromRectAndRadius(cropRect, const Radius.circular(8)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(bgPath, bgPaint);

    // 2. Crop border
    final borderPaint = Paint()
      ..color = AppColors.lightAccent
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawRRect(
      RRect.fromRectAndRadius(cropRect, const Radius.circular(8)),
      borderPaint,
    );

    // 3. Center horizontal guideline
    final guidePaint = Paint()
      ..color = AppColors.lightAccent.withValues(alpha: 0.4)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    final centerY = cropRect.top + cropRect.height / 2;
    canvas.drawLine(
      Offset(cropRect.left + 8, centerY),
      Offset(cropRect.right - 8, centerY),
      guidePaint,
    );

    // 4. Corner Handles
    final handlePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 4.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const cornerLen = 16.0;

    // Top-Left
    canvas.drawLine(cropRect.topLeft, cropRect.topLeft + const Offset(cornerLen, 0), handlePaint);
    canvas.drawLine(cropRect.topLeft, cropRect.topLeft + const Offset(0, cornerLen), handlePaint);

    // Top-Right
    canvas.drawLine(cropRect.topRight, cropRect.topRight + const Offset(-cornerLen, 0), handlePaint);
    canvas.drawLine(cropRect.topRight, cropRect.topRight + const Offset(0, cornerLen), handlePaint);

    // Bottom-Left
    canvas.drawLine(cropRect.bottomLeft, cropRect.bottomLeft + const Offset(cornerLen, 0), handlePaint);
    canvas.drawLine(cropRect.bottomLeft, cropRect.bottomLeft + const Offset(0, -cornerLen), handlePaint);

    // Bottom-Right
    canvas.drawLine(cropRect.bottomRight, cropRect.bottomRight + const Offset(-cornerLen, 0), handlePaint);
    canvas.drawLine(cropRect.bottomRight, cropRect.bottomRight + const Offset(0, -cornerLen), handlePaint);

    // 5. Instruction banner above or below box
    final textSpan = TextSpan(
      text: 'Kéo khung để căn đúng hàng số công tơ',
      style: AppTextStyles.caption.copyWith(
        color: Colors.white,
        backgroundColor: Colors.black.withValues(alpha: 0.6),
        fontWeight: FontWeight.w500,
      ),
    );
    final textPainter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
    )..layout();

    final textOffset = Offset(
      (size.width - textPainter.width) / 2,
      (cropRect.top - textPainter.height - 8).clamp(8.0, size.height - 40.0),
    );
    textPainter.paint(canvas, textOffset);
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter oldDelegate) {
    return oldDelegate.cropRect != cropRect;
  }
}
