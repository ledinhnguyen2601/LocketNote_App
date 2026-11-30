import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/parcel_providers.dart';
import '../data/settings_store.dart';
import '../models/expense.dart';
import '../services/auth_service.dart';
import '../services/sync_engine.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/date_format.dart';
import '../utils/money_format.dart';
import '../widgets/app_avatar_button.dart';
import '../widgets/empty_state.dart';
import '../widgets/expense_tile.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';
import '../widgets/ledger_switcher_chip.dart';
import '../widgets/sync_badge.dart';

class TodayScreen extends ConsumerStatefulWidget {
  final bool? isWebOverride;

  const TodayScreen({super.key, this.isWebOverride});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  List<Expense> _todayExpenses = [];
  bool _isLoading = true;
  int _todayTotalVnd = 0;

  @override
  void initState() {
    super.initState();
    _loadTodayExpenses();
  }

  Future<void> _loadTodayExpenses({bool showLoading = true}) async {
    if (showLoading && _todayExpenses.isEmpty) {
      setState(() => _isLoading = true);
    }
    try {
      final repo = ref.read(expenseRepositoryProvider);
      final list = await repo.getExpensesForToday();
      int total = 0;
      for (final item in list) {
        total += item.amountVnd;
      }
      if (mounted) {
        setState(() {
          _todayExpenses = list;
          _todayTotalVnd = total;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _onRefresh() async {
    final user = ref.read(authStateProvider).value;
    final settings = ref.read(settingsProvider);
    if (user != null) {
      await ref.read(syncEngineProvider).syncNow(
            user: user,
            settings: settings,
            isManual: true,
            onSyncSuccess: (timestamp) {
              ref.read(settingsProvider.notifier).setLastSyncAt(timestamp);
            },
          );
    }
    await _loadTodayExpenses();
  }

  @override
  Widget build(BuildContext context) {
    // Task B1 & R2: Auto-update UI on expense writes, ledger updates, or active ledger switch
    ref.listen(expenseUpdateSignalProvider, (_, _) {
      if (mounted) _loadTodayExpenses(showLoading: false);
    });
    ref.listen(ledgerUpdateSignalProvider, (_, _) {
      if (mounted) _loadTodayExpenses(showLoading: false);
    });
    ref.listen(activeLedgerIdProvider, (prev, next) {
      if (mounted && prev != next) _loadTodayExpenses();
    });

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isWeb = widget.isWebOverride ?? kIsWeb;
    final pendingOrdersCount = isWeb ? 0 : (ref.watch(pendingOrdersCountProvider).value ?? 0);
    final todayFormatted = AppDateFormat.formatDate(DateTime.now().toUtc().millisecondsSinceEpoch);
    // R3 c: Bottom padding = floating tab bar height (88) + safe area + 16
    final bottomPadding = 88.0 + MediaQuery.of(context).padding.bottom + 16.0;

    return Scaffold(
      extendBody: true,
      body: GradientBackground(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _onRefresh,
            child: ListView(
              key: const PageStorageKey('today_screen_list'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(20, 16, 20, bottomPadding),
              children: [
                // Top Row: Ledger Switcher + Avatar Button (G12.2, G12.3)
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    LedgerSwitcherChip(),
                    AppAvatarButton(),
                  ],
                ),
                const SizedBox(height: 12),

                // Header
                Text(
                  'Hôm nay, $todayFormatted',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.title.copyWith(
                    color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                  ),
                ),
                const SizedBox(height: 16),

                // Today Summary Card
                GlassCard(
                  borderRadius: 24,
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tổng chi hôm nay',
                        style: AppTextStyles.captionMedium.copyWith(
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        MoneyFormat.format(_todayTotalVnd),
                        style: AppTextStyles.display.copyWith(
                          color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${_todayExpenses.length} khoản chi đã ghi',
                        style: AppTextStyles.caption.copyWith(
                          color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                if (!isWeb) ...[
                  // Tiện ích Section (Phase D: Quét tính số, Phase E: Quét QR hàng)
                  Text(
                    'Tiện ích',
                    style: AppTextStyles.captionMedium.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  GlassCard(
                    borderRadius: 16,
                    onTap: () => context.push('/meters'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: (isDark ? AppColors.darkAccent : AppColors.lightAccent).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.speed_rounded,
                              color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Quét tính số',
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Điện, nước & hóa đơn',
                                  style: AppTextStyles.caption.copyWith(
                                    color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 14,
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Tile 2: Quét QR hàng (Phase E: P1)
                  GlassCard(
                    borderRadius: 16,
                    onTap: () => context.push('/parcel'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Colors.deepOrange.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.qr_code_scanner_rounded,
                              color: Colors.deepOrange,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      'Quét QR hàng',
                                      style: AppTextStyles.bodyMedium.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                      ),
                                    ),
                                    if (pendingOrdersCount > 0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.orange.withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: Colors.orange.withValues(alpha: 0.5)),
                                        ),
                                        child: Text(
                                          '$pendingOrdersCount đơn đang chờ',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.orange,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  pendingOrdersCount > 0
                                      ? 'Sẵn sàng đối chiếu khi nhận bưu kiện'
                                      : 'Kiểm tra bưu kiện & tránh lừa đảo COD',
                                  style: AppTextStyles.caption.copyWith(
                                    color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 14,
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                if (_isLoading)
                  const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
                else if (_todayExpenses.isEmpty)
                  EmptyState(
                    title: 'Hôm nay chưa có khoản chi nào',
                    subtitle: 'Chụp hình món đồ vừa mua để thêm ngay vào nhật ký.',
                    actionLabel: 'Chụp món đồ đầu tiên',
                    onAction: () => context.push('/camera'),
                  )
                else ...[
                  Text(
                    'Các món đồ đã mua',
                    style: AppTextStyles.captionMedium.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._todayExpenses.map((exp) {
                    return ExpenseTile(
                      title: exp.title,
                      amountVnd: exp.amountVnd,
                      category: exp.category,
                      timeFormatted: AppDateFormat.formatTime(exp.takenAt),
                      localThumbPath: exp.localThumbPath,
                      imageUrl: exp.imageUrl,
                      syncState: SyncBadgeState.fromString(exp.syncStatus),
                      creatorName: exp.createdByName,
                      hasDeleteRequest: exp.hasDeleteRequest,
                      onTap: () async {
                        await context.push('/expense/${exp.id}');
                        _loadTodayExpenses();
                      },
                    );
                  }),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
