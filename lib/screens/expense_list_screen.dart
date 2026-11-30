import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/settings_store.dart';
import '../models/expense.dart';
import '../services/auth_service.dart';
import '../services/connectivity_service.dart';
import '../services/sync_engine.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/date_format.dart';
import '../utils/money_format.dart';
import '../widgets/app_avatar_button.dart';
import '../widgets/category_chip.dart';
import '../widgets/empty_state.dart';
import '../widgets/expense_tile.dart';
import '../widgets/glass_card.dart';
import '../widgets/glass_text_field.dart';
import '../widgets/ledger_switcher_chip.dart';
import '../widgets/month_picker.dart';
import '../widgets/offline_banner.dart';
import '../widgets/section_header.dart';
import '../widgets/sync_badge.dart';

class ExpenseListScreen extends ConsumerStatefulWidget {
  const ExpenseListScreen({super.key});

  @override
  ConsumerState<ExpenseListScreen> createState() => _ExpenseListScreenState();
}

class _ExpenseListScreenState extends ConsumerState<ExpenseListScreen> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  DateTime _selectedDate = DateTime.now();
  String _selectedCategory = 'Tất cả';
  String _searchQuery = '';

  List<Expense> _expenses = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _monthTotalVnd = 0;

  static const int _pageSize = 50;

  static const List<String> _categories = [
    'Tất cả',
    'Ăn uống',
    'Đi lại',
    'Mua sắm',
    'Hóa đơn',
    'Sức khỏe',
    'Khác',
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInitialData();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200 &&
        !_isLoading &&
        !_isLoadingMore &&
        _hasMore) {
      _loadMore();
    }
  }

  Future<void> _loadInitialData({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _isLoading = true;
        _expenses.clear();
        _hasMore = true;
      });
    }

    try {
      final repo = ref.read(expenseRepositoryProvider);
      final total = await repo.getTotalForMonth(_selectedDate.year, _selectedDate.month);
      final items = await repo.getExpensesForMonth(
        _selectedDate.year,
        _selectedDate.month,
        offset: 0,
        limit: _pageSize,
        category: _selectedCategory == 'Tất cả' ? null : _selectedCategory,
        searchQuery: _searchQuery,
      );

      if (mounted) {
        setState(() {
          _monthTotalVnd = total;
          _expenses = items;
          _hasMore = items.length >= _pageSize;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final repo = ref.read(expenseRepositoryProvider);
      final nextItems = await repo.getExpensesForMonth(
        _selectedDate.year,
        _selectedDate.month,
        offset: _expenses.length,
        limit: _pageSize,
        category: _selectedCategory == 'Tất cả' ? null : _selectedCategory,
        searchQuery: _searchQuery,
      );

      if (mounted) {
        setState(() {
          _expenses.addAll(nextItems);
          _hasMore = nextItems.length >= _pageSize;
          _isLoadingMore = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Chào buổi sáng';
    if (hour < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  Map<String, List<Expense>> _groupExpensesByDay(List<Expense> list) {
    final Map<String, List<Expense>> groups = {};
    for (final exp in list) {
      final dateStr = AppDateFormat.formatDate(exp.takenAt);
      groups.putIfAbsent(dateStr, () => []).add(exp);
    }
    return groups;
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
    await _loadInitialData();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(expenseUpdateSignalProvider, (_, _) {
      if (mounted) _loadInitialData(showLoading: false);
    });
    ref.listen(ledgerUpdateSignalProvider, (_, _) {
      if (mounted) _loadInitialData(showLoading: false);
    });
    ref.listen(activeLedgerIdProvider, (prev, next) {
      if (mounted && prev != next) _loadInitialData();
    });
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final authState = ref.watch(authStateProvider);
    final user = authState.value;
    final userName = user?.displayName ?? 'bạn';
    final settings = ref.watch(settingsProvider);
    final isOnline = ref.watch(isOnlineProvider).value ?? true;

    // Budget calculation
    final budget = settings.monthlyBudgetVnd;
    final budgetProgress = budget > 0 ? (_monthTotalVnd / budget).clamp(0.0, 1.0) : 0.0;
    final budgetPercentInt = budget > 0 ? ((_monthTotalVnd / budget) * 100).toInt() : 0;
    // R3 c: Bottom padding = floating tab bar height (88) + safe area + 16
    final bottomPadding = 88.0 + MediaQuery.of(context).padding.bottom + 16.0;

    Color progressColor;
    if (budget > 0 && _monthTotalVnd >= budget) {
      progressColor = isDark ? AppColors.darkDanger : AppColors.lightDanger;
    } else if (budget > 0 && _monthTotalVnd >= (budget * 0.8)) {
      progressColor = isDark ? AppColors.darkWarning : AppColors.lightWarning;
    } else {
      progressColor = isDark ? AppColors.darkAccent : AppColors.lightAccent;
    }

    final groupedExpenses = _groupExpensesByDay(_expenses);

    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _onRefresh,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            key: const PageStorageKey('expense_list_scroll_key'),
            slivers: [
              // Offline banner if offline
              if (!isOnline)
                const SliverToBoxAdapter(
                  child: OfflineBanner(),
                ),

              // Header & Greeting
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          LedgerSwitcherChip(),
                          AppAvatarButton(),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${_getGreeting()}, $userName!',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.title.copyWith(
                          color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Ghi lại từng chi tiêu nhỏ mỗi ngày',
                        style: AppTextStyles.caption.copyWith(
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: MonthPicker(
                            selectedMonth: _selectedDate,
                            onMonthChanged: (newDate) {
                              setState(() => _selectedDate = newDate);
                              _loadInitialData();
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Glass summary card "Chi tiêu tháng MM" with budget progress
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: GlassCard(
                    borderRadius: 24,
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              'Chi tiêu tháng ${_selectedDate.month}',
                              style: AppTextStyles.heading.copyWith(
                                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                              ),
                            ),
                            Text(
                              'Ngân sách: ${MoneyFormat.format(budget)}',
                              style: AppTextStyles.caption.copyWith(
                                color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          MoneyFormat.format(_monthTotalVnd),
                          style: AppTextStyles.display.copyWith(
                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Budget progress bar
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: budgetProgress,
                            minHeight: 8,
                            backgroundColor: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08),
                            valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              'Đã dùng $budgetPercentInt% ngân sách',
                              style: AppTextStyles.caption.copyWith(
                                color: progressColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'Còn lại ${MoneyFormat.format((budget - _monthTotalVnd).clamp(0, double.infinity).toInt())}',
                              style: AppTextStyles.caption.copyWith(
                                color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Search Bar
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                  child: GlassTextField(
                    controller: _searchController,
                    hintText: 'Tìm món đồ, địa điểm, ghi chú...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                              _loadInitialData();
                            },
                          )
                        : null,
                    onChanged: (val) {
                      setState(() => _searchQuery = val);
                      _loadInitialData();
                    },
                  ),
                ),
              ),

              // Horizontal Category Chips
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 48,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: _categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final cat = _categories[index];
                      return Center(
                        child: CategoryChip(
                          label: cat,
                          isSelected: _selectedCategory == cat,
                          onSelected: (_) {
                            setState(() => _selectedCategory = cat);
                            _loadInitialData();
                          },
                        ),
                      );
                    },
                  ),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 12)),

              // Content: Loading / Empty State / Grouped List
              if (_isLoading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_expenses.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: bottomPadding),
                    child: EmptyState(
                      title: 'Chưa có khoản chi nào',
                      subtitle: _searchQuery.isNotEmpty || _selectedCategory != 'Tất cả'
                          ? 'Không tìm thấy chi tiêu phù hợp với bộ lọc.'
                          : 'Bấm nút chụp bên dưới để ghi lại khoản chi đầu tiên.',
                      actionLabel: 'Chụp món đồ đầu tiên',
                      onAction: () => context.push('/camera'),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, bottomPadding),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final dates = groupedExpenses.keys.toList();
                        final dateStr = dates[index];
                        final items = groupedExpenses[dateStr] ?? [];
                        final dayTotal = items.fold<int>(0, (sum, item) => sum + item.amountVnd);

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SectionHeader(
                              title: dateStr,
                              totalAmountVnd: dayTotal,
                            ),
                            ...items.map((exp) {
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
                                  _loadInitialData();
                                },
                              );
                            }),
                            const SizedBox(height: 12),
                          ],
                        );
                      },
                      childCount: groupedExpenses.keys.length,
                    ),
                  ),
                ),

              // Bottom spinner if loading more
              if (_isLoadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
