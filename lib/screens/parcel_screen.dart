import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:locket_note/data/parcel_providers.dart';
import 'package:locket_note/models/parcel_order.dart';
import 'package:locket_note/models/parcel_verdict.dart';
import 'package:locket_note/theme/app_colors.dart';
import 'package:locket_note/theme/text_styles.dart';
import 'package:locket_note/utils/money_format.dart';
import 'package:locket_note/utils/pii_masker.dart';
import 'package:locket_note/widgets/confirm_dialog.dart';
import 'package:locket_note/widgets/empty_state.dart';
import 'package:locket_note/widgets/glass_card.dart';
import 'package:locket_note/widgets/gradient_background.dart';

class ParcelScreen extends ConsumerStatefulWidget {
  const ParcelScreen({super.key});

  @override
  ConsumerState<ParcelScreen> createState() => _ParcelScreenState();
}

class _ParcelScreenState extends ConsumerState<ParcelScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pendingAsync = ref.watch(pendingParcelOrdersProvider);
    final checkedAsync = ref.watch(checkedParcelOrdersProvider);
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
                            'Kiểm tra kiện hàng',
                            style: AppTextStyles.title.copyWith(
                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                            ),
                          ),
                          Text(
                            'Quét QR và đối chiếu thông tin đơn hàng',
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
                      tooltip: 'Thêm đơn chờ',
                      onPressed: () => context.push('/parcel/add'),
                    ),
                  ],
                ),
              ),

              // Tab Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    indicatorSize: TabBarIndicatorSize.tab,
                    dividerColor: Colors.transparent,
                    indicator: BoxDecoration(
                      color: accentColor,
                      borderRadius: BorderRadius.circular(19),
                    ),
                    labelColor: Colors.white,
                    unselectedLabelColor: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    labelStyle: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                    tabs: [
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text('Đang chờ'),
                            const SizedBox(width: 6),
                            pendingAsync.maybeWhen(
                              data: (orders) => orders.isNotEmpty
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.25),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '${orders.length}',
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                              orElse: () => const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                      const Tab(text: 'Đã check'),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Tab Views
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab 1: Đang chờ
                    pendingAsync.when(
                      loading: () => const Center(child: CircularProgressIndicator()),
                      error: (err, _) => Center(child: Text('Lỗi: $err')),
                      data: (orders) {
                        if (orders.isEmpty) {
                          return EmptyState(
                            title: 'Chưa có đơn chờ nào',
                            subtitle: 'Thêm đơn hàng từ ảnh chụp màn hình sàn TMĐT để sẵn sàng kiểm tra khi bưu tá giao hàng.',
                            actionLabel: 'Thêm đơn chờ',
                            onAction: () => context.push('/parcel/add'),
                          );
                        }

                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                          itemCount: orders.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            return _PendingOrderCard(order: orders[index]);
                          },
                        );
                      },
                    ),

                    // Tab 2: Đã check
                    checkedAsync.when(
                      loading: () => const Center(child: CircularProgressIndicator()),
                      error: (err, _) => Center(child: Text('Lỗi: $err')),
                      data: (orders) {
                        if (orders.isEmpty) {
                          return const EmptyState(
                            title: 'Chưa có lịch sử kiểm tra',
                            subtitle: 'Các kiện hàng sau khi được quét đối chiếu và xác nhận nhận hàng sẽ lưu tại đây.',
                          );
                        }

                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                          itemCount: orders.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            return _CheckedOrderCard(order: orders[index]);
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: accentColor,
        icon: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white),
        label: const Text('Quét kiện hàng', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        onPressed: () => context.push('/parcel/verify'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }
}

class _PendingOrderCard extends ConsumerWidget {
  final ParcelOrder order;
  const _PendingOrderCard({required this.order});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Carrier Chip
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _carrierColor(order.carrier).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _carrierColor(order.carrier).withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    order.carrier,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: _carrierColor(order.carrier),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    order.trackingCode,
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // Delete button
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                  onPressed: () async {
                    final confirmed = await ConfirmDialog.show(
                      context,
                      title: 'Xóa đơn chờ này?',
                      message: 'Đơn hàng sẽ bị xóa khỏi danh sách chờ kiểm tra.',
                      confirmText: 'Xóa',
                      isDestructive: true,
                    );
                    if (confirmed == true) {
                      await ref.read(parcelRepositoryProvider).deleteOrder(order.id);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Amount / Payment Type
            Row(
              children: [
                Icon(
                  order.isPrepaid ? Icons.check_circle_outline_rounded : Icons.monetization_on_outlined,
                  size: 16,
                  color: order.isPrepaid ? Colors.green : Colors.orange,
                ),
                const SizedBox(width: 6),
                Text(
                  order.isPrepaid ? 'Đã thanh toán (0₫)' : 'Thu tiền COD: ${MoneyFormat.format(order.amountToPay)}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: order.isPrepaid ? Colors.green : Colors.orange,
                  ),
                ),
              ],
            ),

            if (order.shopName != null && order.shopName!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.storefront_outlined, size: 16, color: Colors.grey),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Shop: ${order.shopName}',
                      style: AppTextStyles.caption,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],

            if (order.recipientPhone != null && order.recipientPhone!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.phone_outlined, size: 16, color: Colors.grey),
                  const SizedBox(width: 6),
                  Text(
                    'SĐT: ${PiiMasker.maskPhone(order.recipientPhone)}',
                    style: AppTextStyles.caption,
                  ),
                  if (order.recipientName != null && order.recipientName!.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '(${PiiMasker.maskName(order.recipientName)})',
                        style: AppTextStyles.caption,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _carrierColor(String carrier) {
    final lower = carrier.toLowerCase();
    if (lower.contains('shopee') || lower.contains('spx')) return Colors.deepOrange;
    if (lower.contains('ghn') || lower.contains('nhanh')) return Colors.orange;
    if (lower.contains('j&t') || lower.contains('jnt')) return Colors.red;
    if (lower.contains('viettel')) return Colors.redAccent;
    if (lower.contains('tiet kiem') || lower.contains('ghtk')) return Colors.green;
    if (lower.contains('ninja')) return Colors.brown;
    return Colors.blueGrey;
  }
}

class _CheckedOrderCard extends StatelessWidget {
  final ParcelOrder order;
  const _CheckedOrderCard({required this.order});

  @override
  Widget build(BuildContext context) {
    final checkedDateStr = order.checkedAt != null
        ? DateFormat('dd/MM/yyyy HH:mm').format(DateTime.fromMillisecondsSinceEpoch(order.checkedAt!))
        : '';

    return GlassCard(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _showProofDialog(context),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.green.withValues(alpha: 0.5)),
                    ),
                    child: const Text(
                      'ĐÃ KIỂM TRA',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green),
                    ),
                  ),
                  const Spacer(),
                  Text(checkedDateStr, style: AppTextStyles.caption),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Mã vận đơn: ${order.trackingCode}',
                style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text('${order.carrier} · ', style: AppTextStyles.caption),
                  Text(
                    order.isPrepaid ? 'Đã thanh toán (0₫)' : 'COD: ${MoneyFormat.format(order.amountToPay)}',
                    style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  const Text('Xem biên bản >', style: TextStyle(fontSize: 12, color: Colors.blue)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showProofDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ProofBottomSheet(order: order),
    );
  }
}

class _ProofBottomSheet extends StatelessWidget {
  final ParcelOrder order;
  const _ProofBottomSheet({required this.order});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    List<FieldComparison> comparisons = [];
    if (order.resultsJson != null && order.resultsJson!.isNotEmpty) {
      try {
        final decoded = jsonDecode(order.resultsJson!);
        if (decoded is List) {
          comparisons = decoded
              .map((c) => FieldComparison.fromMap(Map<String, dynamic>.from(c as Map)))
              .toList();
        } else if (decoded is Map) {
          final list = (decoded['comparisons'] as List<dynamic>?) ?? [];
          comparisons = list
              .map((c) => FieldComparison.fromMap(Map<String, dynamic>.from(c as Map)))
              .toList();
        }
      } catch (_) {}
    }

    final hasPhoto = order.parcelPhotoPath != null && File(order.parcelPhotoPath!).existsSync();

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Biên bản kiểm tra kiện hàng', style: AppTextStyles.title),
                      Text('Mã: ${order.trackingCode}', style: AppTextStyles.caption),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Parcel photo if saved
                if (hasPhoto) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.file(
                      File(order.parcelPhotoPath!),
                      height: 200,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                Text('Chi tiết đối chiếu từng trường', style: AppTextStyles.heading),
                const SizedBox(height: 8),

                if (comparisons.isNotEmpty)
                  Table(
                    columnWidths: const {
                      0: FlexColumnWidth(2.5),
                      1: FlexColumnWidth(3),
                      2: FlexColumnWidth(2),
                    },
                    border: TableBorder.all(
                      color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    children: [
                      TableRow(
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03),
                        ),
                        children: const [
                          Padding(padding: EdgeInsets.all(8), child: Text('Trường thông tin', style: TextStyle(fontWeight: FontWeight.bold))),
                          Padding(padding: EdgeInsets.all(8), child: Text('Thông tin kiện', style: TextStyle(fontWeight: FontWeight.bold))),
                          Padding(padding: EdgeInsets.all(8), child: Text('Kết quả', style: TextStyle(fontWeight: FontWeight.bold))),
                        ],
                      ),
                      ...comparisons.map((c) {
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
                            Padding(padding: const EdgeInsets.all(8), child: Text(c.fieldLabel, style: const TextStyle(fontSize: 13))),
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                c.fieldKey == 'recipientPhone'
                                    ? PiiMasker.maskPhone(c.parcelValue)
                                    : (c.fieldKey == 'recipientName' ? PiiMasker.maskName(c.parcelValue) : (c.parcelValue ?? '—')),
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                c.status.displayLabel,
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: statusColor),
                              ),
                            ),
                          ],
                        );
                      }),
                    ],
                  )
                else
                  const Text('Không có dữ liệu chi tiết đối chiếu.'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
