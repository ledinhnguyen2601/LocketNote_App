import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:locket_note/data/parcel_providers.dart';
import 'package:locket_note/models/parcel_order.dart';
import 'package:locket_note/models/parcel_verdict.dart';
import 'package:locket_note/services/parcel_matcher.dart';
import 'package:locket_note/services/parcel_ocr_parser.dart';
import 'package:locket_note/theme/app_colors.dart';
import 'package:locket_note/theme/text_styles.dart';
import 'package:locket_note/utils/pii_masker.dart';
import 'package:locket_note/widgets/app_toast.dart';
import 'package:locket_note/widgets/buttons.dart';
import 'package:locket_note/widgets/glass_card.dart';
import 'package:locket_note/widgets/gradient_background.dart';

class ParcelVerifyScreen extends ConsumerStatefulWidget {
  const ParcelVerifyScreen({super.key});

  @override
  ConsumerState<ParcelVerifyScreen> createState() => _ParcelVerifyScreenState();
}

class _ParcelVerifyScreenState extends ConsumerState<ParcelVerifyScreen> {
  bool _isProcessing = false;
  String? _scannedImagePath;
  ScannedParcelData? _scannedData;
  ParcelMatchResult? _matchResult;
  ParcelOrder? _selectedTiedOrder;

  Future<void> _captureOrPickImage(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: source);
    if (picked == null) return;

    setState(() {
      _isProcessing = true;
      _scannedImagePath = picked.path;
      _matchResult = null;
      _scannedData = null;
      _selectedTiedOrder = null;
    });

    try {
      final inputImage = InputImage.fromFilePath(picked.path);

      // 1. Barcode and QR Scanning
      final barcodeScanner = BarcodeScanner(formats: [BarcodeFormat.all]);
      final barcodesResult = await barcodeScanner.processImage(inputImage);
      await barcodeScanner.close();

      final barcodeStrings = barcodesResult
          .map((b) => b.rawValue ?? b.displayValue ?? '')
          .where((s) => s.trim().isNotEmpty)
          .toList();

      // 2. Text Recognition (OCR)
      final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final recognizedText = await textRecognizer.processImage(inputImage);
      await textRecognizer.close();

      // 3. Hybrid Label Parser
      final scannedData = ParcelOcrParser.parseShippingLabel(
        barcodes: barcodeStrings,
        ocrText: recognizedText.text,
      );

      // 4. Match against pending orders
      final pendingOrders = await ref.read(parcelRepositoryProvider).getPendingOrders();
      final matchResult = ParcelMatcher.matchAgainstOrders(pendingOrders, scannedData);

      setState(() {
        _scannedData = scannedData;
        _matchResult = matchResult;
        if (matchResult.tiedOrders.isNotEmpty) {
          _selectedTiedOrder = matchResult.tiedOrders.first;
        } else {
          _selectedTiedOrder = matchResult.matchedOrder;
        }
      });
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, 'Lỗi quét kiện hàng: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  Future<void> _confirmReception() async {
    final order = _selectedTiedOrder ?? _matchResult?.matchedOrder;
    if (order == null || _matchResult == null || _scannedImagePath == null) return;

    // Save parcel photo locally to documents/parcels/
    try {
      final docDir = await getApplicationDocumentsDirectory();
      final parcelDir = Directory(p.join(docDir.path, 'parcels'));
      if (!await parcelDir.exists()) {
        await parcelDir.create(recursive: true);
      }

      final savedPhotoPath = p.join(parcelDir.path, '${const Uuid().v4()}.jpg');
      await File(_scannedImagePath!).copy(savedPhotoPath);

      // Re-evaluate comparisons against the chosen order if tied
      final comparisons = _selectedTiedOrder != null && _selectedTiedOrder!.id != _matchResult!.matchedOrder?.id
          ? ParcelMatcher.evaluateOrder(_selectedTiedOrder!, _scannedData!).comparisons
          : _matchResult!.comparisons;

      final resultsJson = ParcelMatchResult(
        verdict: _matchResult!.verdict,
        matchedOrder: order,
        comparisons: comparisons,
        isPrepaidCodAlert: _matchResult!.isPrepaidCodAlert,
      ).toJson();

      await ref.read(parcelRepositoryProvider).markAsChecked(
            order.id,
            parcelPhotoPath: savedPhotoPath,
            resultsJson: resultsJson,
          );

      if (mounted) {
        AppToast.showSuccess(context, 'Đã xác nhận nhận hàng và lưu bằng chứng kiểm tra!');
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, 'Lỗi lưu thông tin: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark ? AppColors.darkAccent : AppColors.lightAccent;

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
                      onPressed: () => context.pop(),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Kiểm tra kiện hàng',
                      style: AppTextStyles.title.copyWith(
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: _isProcessing
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 16),
                            Text('Đang quét mã vạch và nhận diện chữ trên kiện hàng...', style: AppTextStyles.bodyMedium),
                          ],
                        ),
                      )
                    : _matchResult == null
                        ? _buildPickerPrompt(accentColor)
                        : _buildVerificationResults(isDark, accentColor),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPickerPrompt(Color accentColor) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.qr_code_scanner_rounded, size: 80, color: accentColor),
          const SizedBox(height: 20),
          Text(
            'Quét mã vận đơn & nhãn bưu kiện',
            style: AppTextStyles.heading.copyWith(fontSize: 20),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          const Text(
            'Chụp trực tiếp gói hàng hoặc chọn ảnh kiện hàng do người thân/bưu tá gửi qua Zalo.',
            style: TextStyle(color: Colors.grey, fontSize: 14),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 36),
          PrimaryButton(
            label: 'Chụp ảnh kiện hàng (Camera)',
            icon: const Icon(Icons.camera_alt_rounded, color: Colors.white),
            onPressed: () => _captureOrPickImage(ImageSource.camera),
          ),
          const SizedBox(height: 16),
          SecondaryButton(
            label: 'Chọn ảnh từ thư viện / Zalo',
            icon: const Icon(Icons.photo_library_rounded),
            onPressed: () => _captureOrPickImage(ImageSource.gallery),
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationResults(bool isDark, Color accentColor) {
    final result = _matchResult!;
    final verdict = result.verdict;

    Color verdictBg;
    Color verdictBorder;
    IconData verdictIcon;
    String verdictTitle;

    switch (verdict) {
      case ParcelVerdictStatus.match:
        verdictBg = Colors.green.withValues(alpha: 0.15);
        verdictBorder = Colors.green;
        verdictIcon = Icons.check_circle_rounded;
        verdictTitle = 'KHỚP';
        break;
      case ParcelVerdictStatus.reviewNeeded:
        verdictBg = Colors.amber.withValues(alpha: 0.18);
        verdictBorder = Colors.orange;
        verdictIcon = Icons.warning_amber_rounded;
        verdictTitle = 'CẦN XEM LẠI';
        break;
      case ParcelVerdictStatus.mismatch:
        verdictBg = Colors.red.withValues(alpha: 0.15);
        verdictBorder = Colors.red;
        verdictIcon = Icons.cancel_rounded;
        verdictTitle = 'KHÔNG KHỚP';
        break;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Big Verdict Banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: verdictBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: verdictBorder, width: 2),
          ),
          child: Row(
            children: [
              Icon(verdictIcon, size: 44, color: verdictBorder),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      verdictTitle,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: verdictBorder,
                        letterSpacing: 1.0,
                      ),
                    ),
                    Text(
                      verdict == ParcelVerdictStatus.match
                          ? 'Kiện hàng khớp với đơn bạn đã đặt.'
                          : (verdict == ParcelVerdictStatus.reviewNeeded
                              ? 'Có thông tin khác biệt hoặc chưa đọc rõ.'
                              : 'Không khớp với bất kỳ đơn chờ nào.'),
                      style: AppTextStyles.caption.copyWith(fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 2. High Risk Alert (Prepaid vs COD Scam warning)
        if (result.isPrepaidCodAlert) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Icon(Icons.gpp_bad_rounded, size: 32, color: Colors.white),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CẢNH BÁO NGUY CƠ LỪA ĐẢO COD',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Đơn hàng trên sàn đã được thanh toán trước (0₫) nhưng kiện hàng này lại yêu cầu thu tiền COD! '
                        'Tuyệt đối không nhận kiện hoặc trả tiền trước khi kiểm tra lại trên ứng dụng sàn.',
                        style: TextStyle(color: Colors.white, fontSize: 13, height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // 3. P6 Scam Advisory Phrasing (Verbatim for KHÔNG KHỚP)
        if (result.advisoryText != null && result.advisoryText!.isNotEmpty) ...[
          GlassCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: verdict == ParcelVerdictStatus.mismatch ? Colors.red : Colors.orange,
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      result.advisoryText!,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: verdict == ParcelVerdictStatus.mismatch ? Colors.red : (isDark ? Colors.amber[200] : Colors.orange[900]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],

        // 4. Honest Non-Definitive OCR Disclaimer (P6)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Lưu ý: Ứng dụng chỉ đối chiếu thông tin tự động, không khẳng định 100% an toàn hay chắc chắn lừa đảo vì quá trình quét OCR có thể có sai số.',
            style: AppTextStyles.caption.copyWith(color: Colors.grey, fontStyle: FontStyle.italic),
          ),
        ),

        const SizedBox(height: 16),

        // 5. Tie-break selector if multiple orders matched
        if (result.tiedOrders.isNotEmpty) ...[
          GlassCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Chọn đơn tương ứng:', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<ParcelOrder>(
                    initialValue: _selectedTiedOrder ?? result.tiedOrders.first,
                    items: result.tiedOrders.map((o) {
                      return DropdownMenuItem(
                        value: o,
                        child: Text('${o.carrier} - ${o.trackingCode} (${o.shopName ?? "Shop"})'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _selectedTiedOrder = val;
                        });
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],

        // 6. Per-Field Comparison Table
        Text('Chi tiết đối chiếu từng trường', style: AppTextStyles.heading),
        const SizedBox(height: 8),

        if (result.comparisons.isNotEmpty)
          Table(
            columnWidths: const {
              0: FlexColumnWidth(2.5),
              1: FlexColumnWidth(2.8),
              2: FlexColumnWidth(2.8),
              3: FlexColumnWidth(1.9),
            },
            border: TableBorder.all(
              color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            children: [
              TableRow(
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04),
                ),
                children: const [
                  Padding(padding: EdgeInsets.all(8), child: Text('Trường', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                  Padding(padding: EdgeInsets.all(8), child: Text('Đơn đặt', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                  Padding(padding: EdgeInsets.all(8), child: Text('Kiện quét', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                  Padding(padding: EdgeInsets.all(8), child: Text('Kết quả', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                ],
              ),
              ...result.comparisons.map((c) {
                Color statusColor;
                switch (c.status) {
                  case FieldMatchStatus.match:
                    statusColor = Colors.green;
                    break;
                  case FieldMatchStatus.mismatch:
                    statusColor = Colors.red;
                    break;
                  case FieldMatchStatus.unreadable:
                    statusColor = Colors.grey;
                    break;
                }

                return TableRow(
                  children: [
                    Padding(padding: const EdgeInsets.all(8), child: Text(c.fieldLabel, style: const TextStyle(fontSize: 12))),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        c.fieldKey == 'recipientPhone'
                            ? PiiMasker.maskPhone(c.orderValue)
                            : (c.fieldKey == 'recipientName' ? PiiMasker.maskName(c.orderValue) : (c.orderValue ?? '—')),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        c.fieldKey == 'recipientPhone'
                            ? PiiMasker.maskPhone(c.parcelValue)
                            : (c.fieldKey == 'recipientName' ? PiiMasker.maskName(c.parcelValue) : (c.parcelValue ?? '—')),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        c.status.displayLabel,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: statusColor),
                      ),
                    ),
                  ],
                );
              }),
            ],
          ),

        const SizedBox(height: 24),

        // 7. Actions
        if (verdict != ParcelVerdictStatus.mismatch && (_selectedTiedOrder != null || result.matchedOrder != null)) ...[
          PrimaryButton(
            label: 'Xác nhận nhận hàng (Đã check)',
            icon: const Icon(Icons.check_circle_outline_rounded, color: Colors.white),
            onPressed: _confirmReception,
          ),
          const SizedBox(height: 12),
        ],

        SecondaryButton(
          label: 'Quét kiện khác',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () {
            setState(() {
              _matchResult = null;
              _scannedData = null;
              _scannedImagePath = null;
              _selectedTiedOrder = null;
            });
          },
        ),

        const SizedBox(height: 32),
      ],
    );
  }
}
