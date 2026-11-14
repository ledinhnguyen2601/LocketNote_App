import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/meter_providers.dart';
import '../models/expense.dart';
import '../models/meter.dart';
import '../models/meter_reading.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/date_format.dart';
import '../utils/money_format.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

class MeterReadingResultScreen extends ConsumerStatefulWidget {
  final String meterId;
  final String readingId;

  const MeterReadingResultScreen({
    super.key,
    required this.meterId,
    required this.readingId,
  });

  @override
  ConsumerState<MeterReadingResultScreen> createState() => _MeterReadingResultScreenState();
}

class _MeterReadingResultScreenState extends ConsumerState<MeterReadingResultScreen> {
  bool _isExpenseCreated = false;
  bool _isCreatingExpense = false;

  String _buildZaloMessage({
    required Meter meter,
    required MeterReading reading,
    MeterReading? previousReading,
  }) {
    final buffer = StringBuffer();
    final isElectric = meter.isElectric;
    final typeName = isElectric ? 'ĐIỆN' : 'NƯỚC';

    buffer.writeln('THÔNG BÁO TIỀN $typeName - ${meter.name.toUpperCase()}');

    if (previousReading != null) {
      final prevDate = AppDateFormat.formatDate(previousReading.takenAt.millisecondsSinceEpoch);
      final currDate = AppDateFormat.formatDate(reading.takenAt.millisecondsSinceEpoch);
      buffer.writeln('Kỳ chốt: $prevDate - $currDate');
      buffer.writeln('- Chỉ số cũ: ${previousReading.displayValue} ${meter.unitLabel}');
      buffer.writeln('- Chỉ số mới: ${reading.displayValue} ${meter.unitLabel}');
      buffer.writeln('- Tiêu thụ: ${reading.displayConsumption} ${meter.unitLabel}');
    } else {
      buffer.writeln('Ngày chốt: ${AppDateFormat.formatDate(reading.takenAt.millisecondsSinceEpoch)}');
      buffer.writeln('- Chỉ số gốc: ${reading.displayValue} ${meter.unitLabel}');
    }

    if (!reading.isBaseline) {
      buffer.writeln('- Đơn giá: ${MoneyFormat.format(meter.unitPrice)}/${meter.unitLabel}');
      if (meter.fixedFee > 0) {
        buffer.writeln('- Phí cố định: ${MoneyFormat.format(meter.fixedFee)}');
      }
      buffer.writeln('=> TỔNG CỘNG: ${MoneyFormat.format(reading.amountVnd ?? 0)}');
    }

    return buffer.toString();
  }

  Future<void> _copyZaloMessage(String message) async {
    await Clipboard.setData(ClipboardData(text: message));
    if (mounted) {
      AppToast.showSuccess(context, 'Đã sao chép tin nhắn Zalo');
    }
  }

  Future<void> _shareResult({required String message, String? photoPath}) async {
    final files = <XFile>[];
    if (photoPath != null && File(photoPath).existsSync()) {
      files.add(XFile(photoPath));
    }

    try {
      if (files.isNotEmpty) {
        await SharePlus.instance.share(
          ShareParams(
            text: message,
            files: files,
          ),
        );
      } else {
        await SharePlus.instance.share(
          ShareParams(
            text: message,
          ),
        );
      }
    } catch (e) {
      debugPrint('[SHARE] Error: $e');
    }
  }

  Future<void> _createExpense({
    required Meter meter,
    required MeterReading reading,
  }) async {
    if (_isExpenseCreated || reading.amountVnd == null || reading.amountVnd! <= 0) return;

    setState(() => _isCreatingExpense = true);

    try {
      final user = ref.read(authStateProvider).value;
      final uid = user?.uid ?? 'anonymous';
      final activeLedgerId = ref.read(activeLedgerIdProvider);
      final effectiveLedgerId = activeLedgerId.isNotEmpty
          ? activeLedgerId
          : 'personal_$uid';

      final title = meter.isElectric
          ? 'Tiền điện tháng ${reading.takenAt.month}'
          : 'Tiền nước tháng ${reading.takenAt.month}';

      final expense = Expense.create(
        ownerUid: uid,
        title: title,
        amountVnd: reading.amountVnd!,
        category: 'Hóa đơn',
        note: 'Chỉ số ${reading.displayValue} ${meter.unitLabel} (tiêu thụ ${reading.displayConsumption} ${meter.unitLabel})',
        takenAt: reading.takenAt.millisecondsSinceEpoch,
        localImagePath: reading.photoLocalPath,
        localThumbPath: reading.thumbPath,
        ledgerId: effectiveLedgerId,
        createdBy: uid,
        createdByName: user?.displayName ?? 'Bạn',
      );

      final expenseRepo = ref.read(expenseRepositoryProvider);
      await expenseRepo.insert(expense);

      setState(() => _isExpenseCreated = true);

      if (mounted) {
        AppToast.showSuccess(context, 'Đã ghi vào chi tiêu "$title"');
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, 'Lỗi ghi chi tiêu: $e');
      }
    } finally {
      if (mounted) setState(() => _isCreatingExpense = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final meterAsync = ref.watch(meterDetailProvider(widget.meterId));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark ? AppColors.darkAccent : AppColors.lightAccent;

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

              final meterRepo = ref.watch(meterRepositoryProvider);

              return FutureBuilder<MeterReading?>(
                future: meterRepo.getReadingById(widget.readingId),
                builder: (context, readingSnap) {
                  if (readingSnap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final reading = readingSnap.data;
                  if (reading == null) {
                    return const Center(child: Text('Không tìm thấy chỉ số'));
                  }

                  return FutureBuilder<MeterReading?>(
                    future: meterRepo.getLastConfirmedReading(
                      meter.id,
                      beforeTimestamp: reading.takenAt.millisecondsSinceEpoch,
                    ),
                    builder: (context, prevSnap) {
                      final previousReading = prevSnap.data;
                      final message = _buildZaloMessage(
                        meter: meter,
                        reading: reading,
                        previousReading: previousReading,
                      );

                      final isElectric = meter.isElectric;
                      final iconColor = isElectric ? Colors.amber.shade700 : Colors.blue.shade600;

                      return Column(
                        children: [
                          // Header
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            child: Row(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
                                  onPressed: () => context.pop(),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'Kết quả tính tiền',
                                    style: AppTextStyles.title.copyWith(
                                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              children: [
                                // Result Card (M6)
                                GlassCard(
                                  borderRadius: 24,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 44,
                                            height: 44,
                                            decoration: BoxDecoration(
                                              color: iconColor.withValues(alpha: 0.15),
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: Icon(
                                              isElectric ? Icons.bolt_rounded : Icons.water_drop_rounded,
                                              color: iconColor,
                                              size: 24,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  meter.name,
                                                  style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                                                ),
                                                Text(
                                                  '${isElectric ? 'Điện' : 'Nước'} • Ngày ${AppDateFormat.formatDate(reading.takenAt.millisecondsSinceEpoch)}',
                                                  style: AppTextStyles.caption.copyWith(
                                                    color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (reading.isBaseline)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: Colors.teal.withValues(alpha: 0.15),
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                'Chỉ số gốc',
                                                style: AppTextStyles.caption.copyWith(
                                                  color: Colors.teal,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const Divider(height: 24),

                                      // Index numbers breakdown
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text('Chỉ số trước:', style: AppTextStyles.bodyMedium),
                                          Text(
                                            previousReading != null
                                                ? '${previousReading.displayValue} ${meter.unitLabel}'
                                                : 'Chưa có',
                                            style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.w600),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text('Chỉ số mới:', style: AppTextStyles.bodyMedium),
                                          Text(
                                            '${reading.displayValue} ${meter.unitLabel}',
                                            style: AppTextStyles.bodyMedium.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: accentColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text('Tiêu thụ:', style: AppTextStyles.bodyMedium),
                                          Text(
                                            '${reading.displayConsumption} ${meter.unitLabel}',
                                            style: AppTextStyles.bodyMedium.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text('Đơn giá:', style: AppTextStyles.bodyMedium),
                                          Text(
                                            '${MoneyFormat.format(meter.unitPrice)} / ${meter.unitLabel}',
                                            style: AppTextStyles.captionMedium,
                                          ),
                                        ],
                                      ),
                                      if (meter.fixedFee > 0) ...[
                                        const SizedBox(height: 8),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text('Phí cố định:', style: AppTextStyles.bodyMedium),
                                            Text(MoneyFormat.format(meter.fixedFee), style: AppTextStyles.captionMedium),
                                          ],
                                        ),
                                      ],
                                      const Divider(height: 24),

                                      // Total amount
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            'TỔNG TIỀN:',
                                            style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                                          ),
                                          Text(
                                            MoneyFormat.format(reading.amountVnd ?? 0),
                                            style: AppTextStyles.display.copyWith(
                                              color: Colors.green,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),

                                      // Photo thumbnail preview
                                      if (reading.photoLocalPath != null && File(reading.photoLocalPath!).existsSync()) ...[
                                        const SizedBox(height: 16),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(14),
                                          child: Image.file(
                                            File(reading.photoLocalPath!),
                                            width: double.infinity,
                                            height: 180,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 20),

                                // Action Buttons (M6)
                                Row(
                                  children: [
                                    Expanded(
                                      child: SecondaryButton(
                                        label: 'Sao chép Zalo',
                                        icon: const Icon(Icons.copy_rounded, size: 18),
                                        onPressed: () => _copyZaloMessage(message),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: SecondaryButton(
                                        label: 'Chia sẻ',
                                        icon: const Icon(Icons.share_rounded, size: 18),
                                        onPressed: () => _shareResult(
                                          message: message,
                                          photoPath: reading.photoLocalPath,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),

                                // "Ghi vào chi tiêu" Button
                                if (!reading.isBaseline && (reading.amountVnd ?? 0) > 0)
                                  PrimaryButton(
                                    label: _isExpenseCreated ? 'Đã ghi vào chi tiêu' : 'Ghi vào chi tiêu',
                                    icon: Icon(
                                      _isExpenseCreated ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                                      color: Colors.white,
                                    ),
                                    isLoading: _isCreatingExpense,
                                    onPressed: _isExpenseCreated
                                        ? null
                                        : () => _createExpense(meter: meter, reading: reading),
                                  ),
                                const SizedBox(height: 24),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
