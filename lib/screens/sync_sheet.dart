import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/settings_store.dart';
import '../models/expense.dart';
import '../services/auth_service.dart';
import '../services/sync_engine.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/date_format.dart';
import '../utils/money_format.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/sync_badge.dart';

class SyncSheet extends ConsumerStatefulWidget {
  const SyncSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const SyncSheet(),
    );
  }

  @override
  ConsumerState<SyncSheet> createState() => _SyncSheetState();
}

class _SyncSheetState extends ConsumerState<SyncSheet> {
  List<Expense> _pendingExpenses = [];
  bool _isLoading = true;
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _loadPendingList();
  }

  Future<void> _loadPendingList() async {
    setState(() => _isLoading = true);
    final repo = ref.read(expenseRepositoryProvider);
    final list = await repo.getAllPendingOrFailedExpenses();
    if (mounted) {
      setState(() {
        _pendingExpenses = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _triggerSync() async {
    final connectivity = Connectivity();
    List<ConnectivityResult> results;
    try {
      results = await connectivity.checkConnectivity();
    } catch (_) {
      results = [ConnectivityResult.none];
    }

    final isMobile = results.contains(ConnectivityResult.mobile);
    final settings = ref.read(settingsProvider);

    if (isMobile && !settings.syncOverMobileData && mounted) {
      final proceed = await ConfirmDialog.show(
        context,
        title: 'Đồng bộ qua dữ liệu di động',
        message: 'Tính năng đồng bộ qua dữ liệu di động đang TẮT. Bạn có muốn tiếp tục đồng bộ bằng mạng 4G/5G không?',
        confirmText: 'Đồng bộ ngay',
        cancelText: 'Hủy',
      );
      if (proceed != true) return;
    }

    setState(() => _isSyncing = true);
    final authState = ref.read(authStateProvider);
    final user = authState.value;

    await ref.read(syncEngineProvider).syncNow(
          user: user,
          settings: settings,
          isManual: true,
          onSyncSuccess: (timestamp) {
            ref.read(settingsProvider.notifier).setLastSyncAt(timestamp);
          },
        );

    if (mounted) {
      setState(() => _isSyncing = false);
      AppToast.showSuccess(context, 'Đồng bộ hoàn tất');
      _loadPendingList();
    }
  }

  Future<void> _retryAll() async {
    await ref.read(expenseRepositoryProvider).retryAllFailed();
    await _triggerSync();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = ref.watch(settingsProvider);
    final lastSyncText = settings.lastSyncAt != null
        ? AppDateFormat.formatDateTime(settings.lastSyncAt!)
        : 'Chưa đồng bộ lần nào';

    final hasFailed = _pendingExpenses.any((e) => e.syncStatus == 'failed');
    final ledgers = ref.watch(userLedgersProvider).value ?? [];

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Trung tâm đồng bộ',
                style: AppTextStyles.heading.copyWith(
                  color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                ),
              ),
              IconButton(
                key: const Key('sync_sheet_close_button'),
                icon: const Icon(Icons.close_rounded),
                padding: const EdgeInsets.all(12),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Last sync info
          Text(
            'Lần đồng bộ gần nhất: $lastSyncText',
            style: AppTextStyles.caption.copyWith(
              color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
            ),
          ),
          if (ledgers.isNotEmpty) ...[
            const SizedBox(height: 6),
            ...ledgers.map((l) {
              final pullText = l.lastPulledAt != null
                  ? 'Cập nhật từ máy chủ lúc ${AppDateFormat.formatTime(l.lastPulledAt!.millisecondsSinceEpoch)}'
                  : 'Chưa cập nhật từ máy chủ';
              return Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${l.name}: $pullText',
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 12,
                    color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 16),

          // Action buttons
          Row(
            children: [
              Expanded(
                child: PrimaryButton(
                  label: _isSyncing ? 'Đang đồng bộ...' : 'Đồng bộ ngay',
                  icon: const Icon(Icons.sync_rounded),
                  isLoading: _isSyncing,
                  onPressed: _isSyncing ? null : _triggerSync,
                ),
              ),
              if (hasFailed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: SecondaryButton(
                    label: 'Thử lại tất cả',
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: _isSyncing ? null : _retryAll,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),

          // Wi-Fi toggle
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Đồng bộ qua Wi-Fi',
              style: AppTextStyles.body.copyWith(
                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
              ),
            ),
            subtitle: Text(
              'Tự động đồng bộ dữ liệu khi kết nối Wi-Fi',
              style: AppTextStyles.caption.copyWith(
                color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
              ),
            ),
            value: settings.syncOverWifi,
            onChanged: (val) {
              ref.read(settingsProvider.notifier).setSyncOverWifi(val);
            },
          ),
          // Mobile data toggle
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Đồng bộ qua dữ liệu di động (4G/5G)',
              style: AppTextStyles.body.copyWith(
                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
              ),
            ),
            subtitle: Text(
              'Cho phép tự động tải ảnh và đồng bộ qua 4G/5G',
              style: AppTextStyles.caption.copyWith(
                color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
              ),
            ),
            value: settings.syncOverMobileData,
            onChanged: (val) {
              ref.read(settingsProvider.notifier).setSyncOverMobileData(val);
            },
          ),
          const Divider(height: 24),

          // Pending / Failed list header
          Text(
            'Danh sách chờ đồng bộ (${_pendingExpenses.length})',
            style: AppTextStyles.captionMedium.copyWith(
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
            ),
          ),
          const SizedBox(height: 10),

          // Pending / Failed items list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _pendingExpenses.isEmpty
                    ? Center(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.cloud_done_rounded, size: 48, color: isDark ? AppColors.darkSuccess : AppColors.lightSuccess),
                              const SizedBox(height: 12),
                              Text(
                                'Tất cả dữ liệu đã được đồng bộ',
                                style: AppTextStyles.body.copyWith(
                                  color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _pendingExpenses.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final exp = _pendingExpenses[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(vertical: 4),
                            title: Text(
                              exp.title,
                              style: AppTextStyles.body.copyWith(
                                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${MoneyFormat.format(exp.amountVnd)} · ${exp.category}',
                                  style: AppTextStyles.caption.copyWith(
                                    color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                                  ),
                                ),
                                if (exp.lastError != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Đường dẫn: ledgers/${exp.ledgerId ?? "personal"}/expenses/${exp.id} (${exp.deleted ? "Xóa" : "Ghi dữ liệu"})',
                                    style: AppTextStyles.caption.copyWith(
                                      color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                                      fontSize: 11,
                                    ),
                                  ),
                                  Text(
                                    'Lỗi: ${exp.lastError} (Thử lần ${exp.retryCount})',
                                    style: AppTextStyles.caption.copyWith(
                                      color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            trailing: SyncBadge(state: SyncBadgeState.fromString(exp.syncStatus)),
                          );
                        },
                      ),
          ),
        ],
      ),
      ),
    );
  }
}
