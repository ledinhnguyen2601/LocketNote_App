import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/expense_providers.dart';
import '../data/meter_providers.dart';
import '../models/meter.dart';
import '../models/meter_reading.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/date_format.dart';
import '../utils/money_format.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

class MeterDetailScreen extends ConsumerWidget {
  final String meterId;

  const MeterDetailScreen({super.key, required this.meterId});

  Future<void> _deleteMeter(BuildContext context, WidgetRef ref, Meter meter) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Xóa công tơ?',
      message: 'Công tơ "${meter.name}" và toàn bộ lịch sử chỉ số sẽ bị xóa.',
      confirmText: 'Xóa',
      isDestructive: true,
    );

    if (confirmed == true && context.mounted) {
      final activeLedger = ref.read(activeLedgerProvider).value;
      final user = ref.read(authStateProvider).value;
      if (activeLedger != null && !activeLedger.isPersonal) {
        if (activeLedger.ownerUid != user?.uid) {
          AppToast.showError(context, 'Chỉ trưởng sổ mới có quyền xóa công tơ trong sổ nhóm');
          return;
        }
      }

      final repo = ref.read(meterRepositoryProvider);
      await repo.softDeleteMeter(meter.id);
      if (context.mounted) {
        AppToast.showSuccess(context, 'Đã xóa công tơ');
        context.pop();
      }
    }
  }

  Future<void> _deleteReading(BuildContext context, WidgetRef ref, MeterReading reading) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Xóa chỉ số?',
      message: 'Chỉ số ngày ${AppDateFormat.formatDate(reading.takenAt.millisecondsSinceEpoch)} sẽ bị xóa.',
      confirmText: 'Xóa',
      isDestructive: true,
    );

    if (confirmed == true && context.mounted) {
      final activeLedger = ref.read(activeLedgerProvider).value;
      final user = ref.read(authStateProvider).value;
      if (activeLedger != null && !activeLedger.isPersonal) {
        if (activeLedger.ownerUid != user?.uid) {
          AppToast.showError(context, 'Chỉ trưởng sổ mới có quyền xóa chỉ số trong sổ nhóm');
          return;
        }
      }

      final repo = ref.read(meterRepositoryProvider);
      await repo.softDeleteReading(reading.id);
      if (context.mounted) {
        AppToast.showSuccess(context, 'Đã xóa chỉ số');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meterAsync = ref.watch(meterDetailProvider(meterId));
    final readingsAsync = ref.watch(meterReadingsProvider(meterId));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark ? AppColors.darkAccent : AppColors.lightAccent;

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: meterAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('Lỗi: $err', style: AppTextStyles.bodyMedium)),
            data: (meter) {
              if (meter == null) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Không tìm thấy công tơ', style: AppTextStyles.heading.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      SecondaryButton(
                        width: 140,
                        label: 'Quay lại',
                        onPressed: () => context.pop(),
                      ),
                    ],
                  ),
                );
              }

              final isElectric = meter.isElectric;
              final iconColor = isElectric ? Colors.amber.shade700 : Colors.blue.shade600;
              final iconData = isElectric ? Icons.bolt_rounded : Icons.water_drop_rounded;

              return Column(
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
                        Expanded(
                          child: Text(
                            meter.name,
                            style: AppTextStyles.title.copyWith(
                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 22),
                          onPressed: () => context.push('/meters/create', extra: {'meter': meter}),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, size: 22, color: Colors.redAccent),
                          onPressed: () => _deleteMeter(context, ref, meter),
                        ),
                      ],
                    ),
                  ),

                  // Info card & Action
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: GlassCard(
                      borderRadius: 20,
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
                                child: Icon(iconData, color: iconColor, size: 24),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${isElectric ? 'Điện' : 'Nước'} • ${meter.unitLabel}',
                                      style: AppTextStyles.caption.copyWith(
                                        color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                                      ),
                                    ),
                                    Text(
                                      '${MoneyFormat.format(meter.unitPrice)} / ${meter.unitLabel}'
                                      '${meter.fixedFee > 0 ? ' + ${MoneyFormat.format(meter.fixedFee)}' : ''}',
                                      style: AppTextStyles.bodyMedium.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (meter.reminderDay != null)
                                Chip(
                                  avatar: Icon(Icons.notifications_active_rounded, size: 16, color: accentColor),
                                  label: Text('Ngày ${meter.reminderDay}', style: AppTextStyles.caption),
                                  backgroundColor: accentColor.withValues(alpha: 0.1),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          PrimaryButton(
                            label: 'Đọc chỉ số mới',
                            icon: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 20),
                            onPressed: () => context.push('/meters/${meter.id}/scan'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Reading History Title
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      children: [
                        Text(
                          'Lịch sử ghi chỉ số',
                          style: AppTextStyles.captionMedium.copyWith(
                            fontWeight: FontWeight.w600,
                            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Readings list
                  Expanded(
                    child: readingsAsync.when(
                      loading: () => const Center(child: CircularProgressIndicator()),
                      error: (err, _) => Center(child: Text('Lỗi tải lịch sử: $err', style: AppTextStyles.bodyMedium)),
                      data: (readings) {
                        if (readings.isEmpty) {
                          return EmptyState(
                            title: 'Chưa có chỉ số nào',
                            subtitle: 'Nhấn "Đọc chỉ số mới" để chụp ảnh hoặc nhập chỉ số gốc đầu tiên.',
                            actionLabel: 'Đọc chỉ số đầu tiên',
                            onAction: () => context.push('/meters/${meter.id}/scan'),
                          );
                        }

                        return ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          itemCount: readings.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final reading = readings[index];
                            final hasThumb = reading.thumbPath != null && File(reading.thumbPath!).existsSync();

                            return GlassCard(
                              borderRadius: 16,
                              onTap: () => context.push('/meters/${meter.id}/readings/${reading.id}'),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    if (hasThumb)
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: Image.file(
                                          File(reading.thumbPath!),
                                          width: 52,
                                          height: 52,
                                          fit: BoxFit.cover,
                                        ),
                                      )
                                    else
                                      Container(
                                        width: 52,
                                        height: 52,
                                        decoration: BoxDecoration(
                                          color: Colors.grey.withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Icon(
                                          reading.isBaseline ? Icons.flag_rounded : Icons.receipt_long_rounded,
                                          color: isDark ? Colors.white70 : Colors.black54,
                                        ),
                                      ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                AppDateFormat.formatDate(reading.takenAt.millisecondsSinceEpoch),
                                                style: AppTextStyles.caption.copyWith(
                                                  color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              if (reading.isBaseline)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.teal.withValues(alpha: 0.15),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    'Chỉ số gốc',
                                                    style: AppTextStyles.caption.copyWith(
                                                      color: Colors.teal,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Chỉ số: ${reading.displayValue} ${meter.unitLabel}',
                                            style: AppTextStyles.bodyMedium.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                            ),
                                          ),
                                          if (!reading.isBaseline && reading.consumptionTenths != null) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              'Tiêu thụ: ${reading.displayConsumption} ${meter.unitLabel}'
                                              ' • ${reading.amountVnd != null ? MoneyFormat.format(reading.amountVnd!) : ''}',
                                              style: AppTextStyles.captionMedium.copyWith(
                                                color: accentColor,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Colors.grey),
                                      onPressed: () => _deleteReading(context, ref, reading),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
