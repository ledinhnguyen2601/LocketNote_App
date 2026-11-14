import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../data/expense_providers.dart';
import '../data/meter_providers.dart';
import '../models/meter.dart';
import '../models/meter_reading.dart';
import '../services/auth_service.dart';
import '../services/meter_calculator.dart';
import '../services/meter_ocr_parser.dart';
import '../services/photo_pipeline.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/money_format.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';
import '../widgets/meter_crop_overlay.dart';

enum ScanStep {
  pickSource,
  cropImage,
  confirmReading,
}

class MeterScanScreen extends ConsumerStatefulWidget {
  final String meterId;

  const MeterScanScreen({super.key, required this.meterId});

  @override
  ConsumerState<MeterScanScreen> createState() => _MeterScanScreenState();
}

class _MeterScanScreenState extends ConsumerState<MeterScanScreen> {
  ScanStep _step = ScanStep.pickSource;
  bool _isProcessing = false;
  String _processingMessage = '';

  String? _watermarkedPhotoPath;
  String? _thumbPhotoPath;
  String? _croppedImagePath;
  ui.Image? _loadedUiImage;

  // Crop Box state
  Rect _cropRect = Rect.zero;
  Size _viewportSize = Size.zero;

  // Confirm Screen state
  final TextEditingController _digitsController = TextEditingController();
  List<MeterOcrCandidate> _candidates = [];
  bool _hasRedDecimalDigit = true;
  final DateTime _readingDate = DateTime.now();
  bool _dialTurnoverConfirmed = false;
  final bool _forceBaseline = false;

  @override
  void dispose() {
    _digitsController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source, Meter meter) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: source);
      if (picked == null) return;

      setState(() {
        _isProcessing = true;
        _processingMessage = 'Đang xử lý ảnh & đóng dấu thời gian...';
      });

      // 1. Copy picked file to temporary directory so PhotoPipeline doesn't delete user's gallery asset
      final tempDir = await getTemporaryDirectory();
      final tempRawFile = File('${tempDir.path}/meter_raw_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await File(picked.path).copy(tempRawFile.path);

      // 2. Call STRICT PhotoPipeline externally (never modifying it)
      final takenAtMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      final pipelineResult = await PhotoPipeline.processPhoto(
        rawImagePath: tempRawFile.path,
        takenAtUtcMs: takenAtMs,
      );

      _watermarkedPhotoPath = pipelineResult.photoPath;
      _thumbPhotoPath = pipelineResult.thumbPath;

      // 3. Load UI Image to know natural dimensions for cropping
      final bytes = await File(_watermarkedPhotoPath!).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      _loadedUiImage = frame.image;

      _hasRedDecimalDigit = meter.hasRedDecimalDigit;

      setState(() {
        _isProcessing = false;
        _step = ScanStep.cropImage;
      });
    } catch (e) {
      debugPrint('[METER_SCAN] Pick/Pipeline error: $e');
      if (mounted) {
        setState(() => _isProcessing = false);
        AppToast.showError(context, 'Lỗi mở ảnh: $e');
      }
    }
  }

  Future<void> _processCropAndOcr(Meter meter) async {
    if (_loadedUiImage == null || _watermarkedPhotoPath == null) return;

    setState(() {
      _isProcessing = true;
      _processingMessage = 'Đang phóng to & nhận diện chữ số...';
    });

    try {
      final imgW = _loadedUiImage!.width.toDouble();
      final imgH = _loadedUiImage!.height.toDouble();

      // Map screen viewport cropRect to natural image pixel coordinates
      final scaleX = imgW / (_viewportSize.width > 0 ? _viewportSize.width : 1.0);
      final scaleY = imgH / (_viewportSize.height > 0 ? _viewportSize.height : 1.0);

      final cropPx = Rect.fromLTRB(
        (_cropRect.left * scaleX).clamp(0.0, imgW - 10),
        (_cropRect.top * scaleY).clamp(0.0, imgH - 10),
        (_cropRect.right * scaleX).clamp(10.0, imgW),
        (_cropRect.bottom * scaleY).clamp(10.0, imgH),
      );

      // Perform crop using standard dart:ui PictureRecorder
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final dst = Rect.fromLTWH(0, 0, cropPx.width, cropPx.height);
      canvas.drawImageRect(_loadedUiImage!, cropPx, dst, Paint()..filterQuality = FilterQuality.high);
      final picture = recorder.endRecording();
      final croppedImg = await picture.toImage(cropPx.width.round(), cropPx.height.round());
      final pngByteData = await croppedImg.toByteData(format: ui.ImageByteFormat.png);

      final tempDir = await getTemporaryDirectory();
      final cropFile = File('${tempDir.path}/crop_${DateTime.now().millisecondsSinceEpoch}.png');
      await cropFile.writeAsBytes(pngByteData!.buffer.asUint8List());
      _croppedImagePath = cropFile.path;

      // Run ML Kit Latin OCR
      String rawOcrText = '';
      try {
        final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
        final inputImage = InputImage.fromFilePath(cropFile.path);
        final recognizedText = await textRecognizer.processImage(inputImage);
        rawOcrText = recognizedText.text;
        await textRecognizer.close();
      } catch (ocrErr) {
        debugPrint('[METER_SCAN] ML Kit recognition notice: $ocrErr');
      }

      // Parse candidate sequences (4-7 digits) with MeterOcrParser
      _candidates = MeterOcrParser.parse(
        rawText: rawOcrText,
        targetDigits: meter.counterDigits,
        hasRedDecimalDigit: _hasRedDecimalDigit,
      );

      if (_candidates.isNotEmpty) {
        final top = _candidates.first;
        _digitsController.text = top.digits;
      } else {
        _digitsController.text = '';
      }

      setState(() {
        _isProcessing = false;
        _step = ScanStep.confirmReading;
      });
    } catch (e) {
      debugPrint('[METER_SCAN] Crop/OCR error: $e');
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _step = ScanStep.confirmReading;
        });
        AppToast.showError(context, 'Không thể nhận diện tự động, vui lòng nhập số bằng tay');
      }
    }
  }

  int _computeTenthsFromInput(String rawDigits, bool hasRedDecimal) {
    final clean = rawDigits.replaceAll(RegExp(r'[^\d]'), '');
    final val = int.tryParse(clean) ?? 0;
    if (hasRedDecimal) {
      return val; // Last digit is tenths
    }
    return val * 10;
  }

  Future<void> _confirmAndSave(Meter meter, MeterReading? previousReading, List<int> historicalConsumptions) async {
    final cleanDigits = _digitsController.text.replaceAll(RegExp(r'[^\d]'), '');
    if (cleanDigits.isEmpty) {
      AppToast.showError(context, 'Vui lòng nhập các chữ số trên mặt công tơ');
      return;
    }

    final currentTenths = _computeTenthsFromInput(cleanDigits, _hasRedDecimalDigit);
    final prevTenths = (_forceBaseline || previousReading == null) ? null : previousReading.valueTenths;

    // Run MeterCalculator
    var calc = MeterCalculator.calculate(
      currentTenths: currentTenths,
      previousTenths: prevTenths,
      unitPrice: meter.unitPrice,
      fixedFee: meter.fixedFee,
      counterDigits: meter.counterDigits,
      dialTurnoverConfirmed: _dialTurnoverConfirmed,
      historicalPeriodConsumptionsTenths: historicalConsumptions,
    );

    // If dial rollover detected and not yet confirmed, ask user
    if (calc.isDialRolloverPossible && !_dialTurnoverConfirmed) {
      final confirmRollover = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Công tơ đã quay vòng?'),
          content: Text(
            'Chỉ số hiện tại (${(currentTenths / 10).toStringAsFixed(1)}) nhỏ hơn chỉ số trước (${(previousReading!.valueTenths / 10).toStringAsFixed(1)}).\n\n'
            'Nếu công tơ đã chạy hết vòng ${meter.counterDigits} số và quay về 0, hãy xác nhận "Đã quay vòng".',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Kiểm tra lại số'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Đã quay vòng'),
            ),
          ],
        ),
      );

      if (confirmRollover == true) {
        setState(() => _dialTurnoverConfirmed = true);
        calc = MeterCalculator.calculate(
          currentTenths: currentTenths,
          previousTenths: prevTenths,
          unitPrice: meter.unitPrice,
          fixedFee: meter.fixedFee,
          counterDigits: meter.counterDigits,
          dialTurnoverConfirmed: true,
          historicalPeriodConsumptionsTenths: historicalConsumptions,
        );
      } else {
        return;
      }
    }

    setState(() => _isProcessing = true);

    try {
      final user = ref.read(authStateProvider).value;
      final uid = user?.uid ?? 'anonymous';
      final activeLedgerId = ref.read(activeLedgerIdProvider);
      final effectiveLedgerId = activeLedgerId.isNotEmpty
          ? activeLedgerId
          : 'personal_$uid';

      final reading = MeterReading.create(
        meterId: meter.id,
        ledgerId: effectiveLedgerId,
        valueTenths: currentTenths,
        photoLocalPath: _watermarkedPhotoPath,
        thumbPath: _thumbPhotoPath,
        takenAt: _readingDate,
        source: _candidates.isNotEmpty ? 'ocr' : 'manual',
        ocrRaw: _candidates.isNotEmpty ? _candidates.first.rawSnippet : null,
        confirmed: true,
        isBaseline: calc.isBaseline,
        consumptionTenths: calc.isBaseline ? null : calc.consumptionTenths,
        amountVnd: calc.isBaseline ? null : calc.amountVnd,
        createdBy: uid,
      );

      final repo = ref.read(meterRepositoryProvider);
      await repo.insertReading(reading);

      if (mounted) {
        AppToast.showSuccess(context, 'Đã lưu chỉ số thành công');
        // Replace current screen with Result Card screen
        context.pushReplacement('/meters/${meter.id}/readings/${reading.id}');
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, 'Lỗi lưu chỉ số: $e');
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final meterAsync = ref.watch(meterDetailProvider(widget.meterId));
    final prevReadingAsync = ref.watch(lastConfirmedReadingProvider(widget.meterId));
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: meterAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('Lỗi: $err')),
            data: (meter) {
              if (meter == null) {
                return const Center(child: Text('Không tìm thấy công tơ'));
              }

              if (_isProcessing) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(_processingMessage, style: AppTextStyles.bodyMedium),
                    ],
                  ),
                );
              }

              switch (_step) {
                case ScanStep.pickSource:
                  return _buildPickSourceStep(context, meter, isDark);
                case ScanStep.cropImage:
                  return _buildCropStep(context, meter, isDark);
                case ScanStep.confirmReading:
                  final prevReading = prevReadingAsync.value;
                  return _buildConfirmStep(context, meter, prevReading, isDark);
              }
            },
          ),
        ),
      ),
    );
  }

  Widget _buildPickSourceStep(BuildContext context, Meter meter, bool isDark) {
    final accentColor = isDark ? AppColors.darkAccent : AppColors.lightAccent;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
                onPressed: () => context.pop(),
              ),
              const SizedBox(width: 4),
              Text(
                'Chụp ảnh ${meter.name}',
                style: AppTextStyles.title.copyWith(
                  color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                ),
              ),
            ],
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              meter.isElectric ? Icons.bolt_rounded : Icons.water_drop_rounded,
              size: 80,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Chọn nguồn ảnh công tơ',
            style: AppTextStyles.heading.copyWith(
              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Chụp trực tiếp tại công tơ hoặc chọn ảnh có sẵn từ thư viện ảnh',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMedium.copyWith(
              color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
            ),
          ),
          const Spacer(),
          PrimaryButton(
            label: 'Chụp ảnh mới',
            icon: const Icon(Icons.camera_alt_rounded, color: Colors.white),
            onPressed: () => _pickImage(ImageSource.camera, meter),
          ),
          const SizedBox(height: 12),
          SecondaryButton(
            label: 'Chọn từ thư viện',
            icon: const Icon(Icons.photo_library_rounded),
            onPressed: () => _pickImage(ImageSource.gallery, meter),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildCropStep(BuildContext context, Meter meter, bool isDark) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
                onPressed: () => setState(() => _step = ScanStep.pickSource),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Căn khung chữ số',
                  style: AppTextStyles.title.copyWith(
                    color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              _viewportSize = Size(constraints.maxWidth, constraints.maxHeight);

              return Stack(
                fit: StackFit.expand,
                children: [
                  Image.file(
                    File(_watermarkedPhotoPath!),
                    fit: BoxFit.fill,
                  ),
                  MeterCropOverlay(
                    initialCropRect: _cropRect,
                    onCropRectChanged: (newRect) {
                      _cropRect = newRect;
                    },
                  ),
                ],
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: PrimaryButton(
            label: 'Xong, nhận diện chữ số',
            icon: const Icon(Icons.check_rounded, color: Colors.white),
            onPressed: () => _processCropAndOcr(meter),
          ),
        ),
      ],
    );
  }

  Widget _buildConfirmStep(BuildContext context, Meter meter, MeterReading? prevReading, bool isDark) {
    final accentColor = isDark ? AppColors.darkAccent : AppColors.lightAccent;
    final cleanDigits = _digitsController.text.replaceAll(RegExp(r'[^\d]'), '');
    final currentTenths = _computeTenthsFromInput(cleanDigits, _hasRedDecimalDigit);
    final displayVal = (currentTenths / 10).toStringAsFixed(1);

    final isBaseline = _forceBaseline || prevReading == null;
    final prevTenths = isBaseline ? null : prevReading.valueTenths;

    final repo = ref.read(meterRepositoryProvider);

    return FutureBuilder<List<int>>(
      future: repo.getHistoricalConsumptions(meter.id, limit: 3),
      builder: (context, snapshot) {
        final historical = snapshot.data ?? [];
        final calc = MeterCalculator.calculate(
          currentTenths: currentTenths,
          previousTenths: prevTenths,
          unitPrice: meter.unitPrice,
          fixedFee: meter.fixedFee,
          counterDigits: meter.counterDigits,
          dialTurnoverConfirmed: _dialTurnoverConfirmed,
          historicalPeriodConsumptionsTenths: historical,
        );

        return Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
                    onPressed: () => setState(() => _step = ScanStep.cropImage),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Xác nhận chỉ số',
                    style: AppTextStyles.title.copyWith(
                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                children: [
                  // Zoomed photo crop preview (M3, M7)
                  if (_croppedImagePath != null && File(_croppedImagePath!).existsSync())
                    GlassCard(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.zoom_in_rounded, size: 18, color: accentColor),
                              const SizedBox(width: 6),
                              Text(
                                'Ảnh phóng to mặt số công tơ',
                                style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.file(
                              File(_croppedImagePath!),
                              width: double.infinity,
                              height: 120,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),

                  // Editable numeric input field (M3, M7)
                  GlassCard(
                    borderRadius: 18,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Các chữ số đọc được',
                          style: AppTextStyles.captionMedium.copyWith(
                            fontWeight: FontWeight.w600,
                            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _digitsController,
                          keyboardType: TextInputType.number,
                          style: AppTextStyles.display.copyWith(
                            letterSpacing: 4.0,
                            color: accentColor,
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: InputDecoration(
                            hintText: '00000',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Giá trị ghi nhận: $displayVal ${meter.unitLabel}',
                          style: AppTextStyles.bodyMedium.copyWith(
                            fontWeight: FontWeight.w600,
                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                          ),
                        ),

                        // Candidate chips (if any alternate candidates exist)
                        if (_candidates.length > 1) ...[
                          const SizedBox(height: 12),
                          Text('Gợi ý từ ảnh:', style: AppTextStyles.caption),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            children: _candidates.map((c) {
                              final isSelected = _digitsController.text == c.digits;
                              return ChoiceChip(
                                label: Text(c.digits),
                                selected: isSelected,
                                onSelected: (_) {
                                  setState(() {
                                    _digitsController.text = c.digits;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                        ],

                        const Divider(height: 24),

                        // Decimal Switch (M3, M7)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            'Số đỏ cuối là phần thập phân',
                            style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.w500),
                          ),
                          subtitle: Text(
                            _hasRedDecimalDigit
                                ? 'Chữ số cuối cùng là hàng 0.1 ${meter.unitLabel}'
                                : 'Toàn bộ các số là số nguyên',
                            style: AppTextStyles.caption,
                          ),
                          value: _hasRedDecimalDigit,
                          onChanged: (val) {
                            setState(() => _hasRedDecimalDigit = val);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Honesty Disclaimer Banner (M7)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline_rounded, color: Colors.amber, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Hệ thống AI có thể nhận diện sai do phản quang hoặc mặt kính mờ. '
                            'Vui lòng đối chiếu với ảnh phóng to phía trên. '
                            'Đối với đồng hồ nước, chỉ nhập hàng số màu đen, bỏ qua các kim tròn màu đỏ.',
                            style: AppTextStyles.caption.copyWith(
                              color: isDark ? Colors.amber.shade200 : Colors.amber.shade900,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Calculation preview or Baseline notice (M4, M5)
                  GlassCard(
                    borderRadius: 18,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (calc.isBaseline) ...[
                          Row(
                            children: [
                              const Icon(Icons.flag_rounded, color: Colors.teal),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Đây là chỉ số gốc',
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.teal,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Chỉ số này sẽ được lưu làm mốc tính tiêu thụ cho các kỳ tiếp theo. Không phát sinh số tiền ở kỳ gốc.',
                            style: AppTextStyles.caption,
                          ),
                        ] else ...[
                          Text(
                            'Dự tính hóa đơn kỳ này',
                            style: AppTextStyles.captionMedium.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Chỉ số trước:', style: AppTextStyles.caption),
                              Text(
                                '${prevReading?.displayValue} ${meter.unitLabel}',
                                style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Tiêu thụ:', style: AppTextStyles.caption),
                              Text(
                                calc.formattedConsumption(unitLabel: meter.unitLabel),
                                style: AppTextStyles.bodyMedium.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: accentColor,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Thành tiền:', style: AppTextStyles.caption),
                              Text(
                                MoneyFormat.format(calc.amountVnd),
                                style: AppTextStyles.heading.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                              ),
                            ],
                          ),

                          // 3x Spike Warning Banner (M5)
                          if (calc.isSpikeWarning) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.red.withValues(alpha: 0.4)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 20),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Cảnh báo: Tiêu thụ cao bất thường (gấp ${(calc.spikeRatio ?? 0).toStringAsFixed(1)} lần trung bình 3 kỳ trước: ${((calc.averageHistoricalConsumptionTenths ?? 0) / 10).toStringAsFixed(1)} ${meter.unitLabel}).',
                                      style: AppTextStyles.caption.copyWith(color: Colors.redAccent),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  PrimaryButton(
                    label: calc.isBaseline ? 'Lưu chỉ số gốc' : 'Xác nhận & Tính tiền',
                    onPressed: () => _confirmAndSave(meter, prevReading, historical),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
