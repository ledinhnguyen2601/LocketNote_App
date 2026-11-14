import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/expense_providers.dart';
import '../data/meter_providers.dart';
import '../models/meter.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/money_format.dart';
import '../widgets/empty_state.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

class MetersScreen extends ConsumerWidget {
  const MetersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metersAsync = ref.watch(activeLedgerMetersProvider);
    final activeLedger = ref.watch(activeLedgerProvider).value;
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
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Quét tính số',
                            style: AppTextStyles.title.copyWith(
                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                            ),
                          ),
                          if (activeLedger != null)
                            Text(
                              activeLedger.name,
                              style: AppTextStyles.caption.copyWith(
                                color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_rounded, size: 28),
                      color: accentColor,
                      onPressed: () => context.push('/meters/create'),
                    ),
                  ],
                ),
              ),

              // Content
              Expanded(
                child: metersAsync.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(
                    child: Text('Lỗi tải danh sách: $err', style: AppTextStyles.bodyMedium),
                  ),
                  data: (meters) {
                    if (meters.isEmpty) {
                      return EmptyState(
                        title: 'Chưa có công tơ nào',
                        subtitle: 'Tạo công tơ điện hoặc nước đầu tiên để bắt đầu quét và tính tiền tự động.',
                        actionLabel: 'Tạo công tơ mới',
                        onAction: () => context.push('/meters/create'),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      itemCount: meters.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final meter = meters[index];
                        return _MeterCard(meter: meter);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: accentColor,
        onPressed: () => context.push('/meters/create'),
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text('Thêm công tơ', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class _MeterCard extends ConsumerWidget {
  final Meter meter;

  const _MeterCard({required this.meter});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lastReadingAsync = ref.watch(lastConfirmedReadingProvider(meter.id));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark ? AppColors.darkAccent : AppColors.lightAccent;

    final isElectric = meter.isElectric;
    final iconColor = isElectric ? Colors.amber.shade700 : Colors.blue.shade600;
    final iconData = isElectric ? Icons.bolt_rounded : Icons.water_drop_rounded;

    return GlassCard(
      borderRadius: 20,
      onTap: () => context.push('/meters/${meter.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(iconData, color: iconColor, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          meter.name,
                          style: AppTextStyles.bodyMedium.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (isElectric ? Colors.amber : Colors.blue).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isElectric ? 'Điện' : 'Nước',
                          style: AppTextStyles.caption.copyWith(
                            fontWeight: FontWeight.w600,
                            color: isElectric ? Colors.amber.shade800 : Colors.blue.shade800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Đơn giá: ${MoneyFormat.format(meter.unitPrice)} / ${meter.unitLabel}'
                    '${meter.fixedFee > 0 ? ' + ${MoneyFormat.format(meter.fixedFee)}' : ''}',
                    style: AppTextStyles.caption.copyWith(
                      color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  lastReadingAsync.when(
                    data: (reading) {
                      if (reading == null) {
                        return Text(
                          'Chưa có chỉ số gốc',
                          style: AppTextStyles.caption.copyWith(
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                            fontStyle: FontStyle.italic,
                          ),
                        );
                      }
                      return Text(
                        'Chỉ số gần nhất: ${reading.displayValue} ${meter.unitLabel}',
                        style: AppTextStyles.captionMedium.copyWith(
                          fontWeight: FontWeight.w600,
                          color: accentColor,
                        ),
                      );
                    },
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
