import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:locket_note/data/parcel_providers.dart';
import 'package:locket_note/models/parcel_order.dart';
import 'package:locket_note/services/parcel_ocr_parser.dart';
import 'package:locket_note/theme/app_colors.dart';
import 'package:locket_note/theme/text_styles.dart';
import 'package:locket_note/widgets/app_toast.dart';
import 'package:locket_note/widgets/buttons.dart';
import 'package:locket_note/widgets/glass_card.dart';
import 'package:locket_note/widgets/glass_text_field.dart';
import 'package:locket_note/widgets/gradient_background.dart';

class ParcelAddScreen extends ConsumerStatefulWidget {
  const ParcelAddScreen({super.key});

  @override
  ConsumerState<ParcelAddScreen> createState() => _ParcelAddScreenState();
}

class _ParcelAddScreenState extends ConsumerState<ParcelAddScreen> {
  final _trackingController = TextEditingController();
  final _carrierController = TextEditingController(text: 'Shopee Express');
  final _shopController = TextEditingController();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _amountController = TextEditingController(text: '0');
  final _orderIdController = TextEditingController();
  final _productController = TextEditingController();

  String _paymentType = 'prepaid';
  bool _isProcessingOcr = false;
  String? _trackingError;

  final List<String> _carriers = [
    'Shopee Express',
    'GHN',
    'J&T Express',
    'Viettel Post',
    'GHTK',
    'Ninja Van',
    'Best Express',
    'Khác',
  ];

  @override
  void dispose() {
    _trackingController.dispose();
    _carrierController.dispose();
    _shopController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _amountController.dispose();
    _orderIdController.dispose();
    _productController.dispose();
    super.dispose();
  }

  Future<void> _pickAndScanScreenshot() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    setState(() {
      _isProcessingOcr = true;
    });

    try {
      final inputImage = InputImage.fromFilePath(picked.path);
      final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final recognizedText = await textRecognizer.processImage(inputImage);
      await textRecognizer.close();

      final parsed = ParcelOcrParser.parsePurchaseScreenshot(recognizedText.text);

      setState(() {
        if (parsed.trackingCode != 'CHƯA_RÕ' && parsed.trackingCode.isNotEmpty) {
          _trackingController.text = parsed.trackingCode;
          _trackingError = null;
        }
        _carrierController.text = parsed.carrier;
        if (parsed.shopName != null) _shopController.text = parsed.shopName!;
        if (parsed.recipientName != null) _nameController.text = parsed.recipientName!;
        if (parsed.recipientPhone != null) _phoneController.text = parsed.recipientPhone!;
        if (parsed.recipientAddress != null) _addressController.text = parsed.recipientAddress!;
        _amountController.text = parsed.amountToPay.toString();
        _paymentType = parsed.paymentType;
        if (parsed.orderId != null) _orderIdController.text = parsed.orderId!;
        if (parsed.productNames != null) _productController.text = parsed.productNames!;
      });

      if (mounted) {
        AppToast.showSuccess(context, 'Đã trích xuất thông tin từ ảnh chụp màn hình!');
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, 'Lỗi quét ảnh: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingOcr = false;
        });
      }
    }
  }

  Future<void> _saveOrder() async {
    final tracking = _trackingController.text.trim();
    if (tracking.isEmpty) {
      setState(() {
        _trackingError = 'Vui lòng nhập mã vận đơn';
      });
      return;
    }

    final carrier = _carrierController.text.trim().isEmpty ? 'Khác' : _carrierController.text.trim();
    final amount = int.tryParse(_amountController.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

    final order = ParcelOrder.create(
      trackingCode: tracking,
      carrier: carrier,
      shopName: _shopController.text.trim().isNotEmpty ? _shopController.text.trim() : null,
      recipientName: _nameController.text.trim().isNotEmpty ? _nameController.text.trim() : null,
      recipientPhone: _phoneController.text.trim().isNotEmpty ? _phoneController.text.trim() : null,
      recipientAddress: _addressController.text.trim().isNotEmpty ? _addressController.text.trim() : null,
      amountToPay: amount,
      paymentType: _paymentType,
      orderId: _orderIdController.text.trim().isNotEmpty ? _orderIdController.text.trim() : null,
      productNames: _productController.text.trim().isNotEmpty ? _productController.text.trim() : null,
    );

    await ref.read(parcelRepositoryProvider).insertOrder(order);

    if (mounted) {
      AppToast.showSuccess(context, 'Đã lưu đơn chờ!');
      context.pop();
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
              // Top Bar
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
                      'Thêm đơn chờ kiểm tra',
                      style: AppTextStyles.title.copyWith(
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Gallery OCR Trigger Card
                      GlassCard(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              Icon(Icons.document_scanner_rounded, size: 40, color: accentColor),
                              const SizedBox(height: 8),
                              const Text(
                                'Tự động điền từ ảnh chụp màn hình sàn TMĐT',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Chụp màn hình chi tiết đơn trên Shopee, Lazada, TikTok, Tiki...',
                                style: TextStyle(fontSize: 12, color: Colors.grey),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 12),
                              if (_isProcessingOcr)
                                const CircularProgressIndicator()
                              else
                                SecondaryButton(
                                  label: 'Chọn ảnh từ thư viện',
                                  icon: const Icon(Icons.photo_library_rounded),
                                  onPressed: _pickAndScanScreenshot,
                                ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Form Fields
                      Text('Thông tin đơn hàng', style: AppTextStyles.heading),
                      const SizedBox(height: 12),

                      // Tracking Code (Required)
                      GlassTextField(
                        controller: _trackingController,
                        labelText: 'Mã vận đơn *',
                        hintText: 'VD: SPXVN04123456789',
                        errorText: _trackingError,
                        onChanged: (_) {
                          if (_trackingError != null) {
                            setState(() => _trackingError = null);
                          }
                        },
                      ),
                      const SizedBox(height: 12),

                      // Carrier Dropdown
                      DropdownButtonFormField<String>(
                        initialValue: _carriers.contains(_carrierController.text) ? _carrierController.text : 'Khác',
                        decoration: InputDecoration(
                          labelText: 'Đơn vị vận chuyển',
                          filled: true,
                          fillColor: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.04),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        items: _carriers.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _carrierController.text = val;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 12),

                      // Payment Type
                      Row(
                        children: [
                          const Text('Hình thức: ', style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('Đã thanh toán trước (0₫)'),
                            selected: _paymentType == 'prepaid',
                            onSelected: (selected) {
                              if (selected) {
                                setState(() {
                                  _paymentType = 'prepaid';
                                  _amountController.text = '0';
                                });
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('Thu tiền COD'),
                            selected: _paymentType == 'cod',
                            onSelected: (selected) {
                              if (selected) {
                                setState(() {
                                  _paymentType = 'cod';
                                });
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Amount to Pay
                      if (_paymentType == 'cod') ...[
                        GlassTextField(
                          controller: _amountController,
                          labelText: 'Số tiền COD cần thanh toán (₫)',
                          hintText: '0',
                          keyboardType: TextInputType.number,
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Shop / Sender
                      GlassTextField(
                        controller: _shopController,
                        labelText: 'Tên Shop / Người gửi',
                        hintText: 'VD: Official Store',
                      ),
                      const SizedBox(height: 12),

                      // Recipient Name
                      GlassTextField(
                        controller: _nameController,
                        labelText: 'Tên người nhận',
                        hintText: 'VD: Nguyễn Văn Anh',
                      ),
                      const SizedBox(height: 12),

                      // Phone Number
                      GlassTextField(
                        controller: _phoneController,
                        labelText: 'Số điện thoại nhận',
                        hintText: 'VD: 0987654321',
                        keyboardType: TextInputType.phone,
                      ),
                      const SizedBox(height: 12),

                      // Recipient Address
                      GlassTextField(
                        controller: _addressController,
                        labelText: 'Địa chỉ nhận hàng',
                        hintText: 'Số nhà, đường, phường, quận...',
                        maxLines: 2,
                      ),
                      const SizedBox(height: 12),

                      // Order ID
                      GlassTextField(
                        controller: _orderIdController,
                        labelText: 'Mã đơn hàng sàn (nếu có)',
                        hintText: 'VD: 241114ABCD',
                      ),
                      const SizedBox(height: 12),

                      // Product names / note
                      GlassTextField(
                        controller: _productController,
                        labelText: 'Tên món đồ / Sản phẩm',
                        hintText: 'VD: Áo thun nam, ốp lưng...',
                      ),

                      const SizedBox(height: 24),

                      // Save Button
                      PrimaryButton(
                        label: 'Lưu đơn chờ',
                        icon: const Icon(Icons.save_rounded, color: Colors.white),
                        onPressed: _saveOrder,
                      ),

                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
