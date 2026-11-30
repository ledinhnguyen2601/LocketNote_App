import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/settings_store.dart';
import '../models/expense.dart';
import '../services/auth_service.dart';
import '../services/export_service.dart';
import '../services/sync_engine.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/money_format.dart';
import '../widgets/app_avatar_button.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/empty_state.dart';
import '../widgets/glass_card.dart';
import '../widgets/ledger_switcher_chip.dart';
import '../widgets/month_picker.dart';
import '../widgets/section_header.dart';

class SummaryScreen extends ConsumerStatefulWidget {
  const SummaryScreen({super.key});

  @override
  ConsumerState<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends ConsumerState<SummaryScreen> {
  final ExportService _exportService = ExportService();

  DateTime _selectedDate = DateTime.now();
  bool _isLoading = true;
  bool _isExporting = false;

  int _monthTotalVnd = 0;
  double? _comparisonPercent;
  Map<String, int> _categoryTotals = {};
  Map<int, int> _dailyTotals = {};
  List<Expense> _topExpenses = [];
  Map<String, int> _memberTotals = {};

  // Consistent category palette
  static const Map<String, Color> _categoryColors = {
    'Ăn uống': Color(0xFFF97316),
    'Đi lại': Color(0xFF06B6D4),
    'Mua sắm': Color(0xFFEC4899),
    'Hóa đơn': Color(0xFF8B5CF6),
    'Sức khỏe': Color(0xFF10B981),
    'Khác': Color(0xFF64748B),
  };

  @override
  void initState() {
    super.initState();
    _loadSummaryData();
  }

  Future<void> _loadSummaryData({bool showLoading = true}) async {
    if (showLoading && _monthTotalVnd == 0) {
      setState(() => _isLoading = true);
    }
    final year = _selectedDate.year;
    final month = _selectedDate.month;

    try {
      final repo = ref.read(expenseRepositoryProvider);
      final total = await repo.getTotalForMonth(year, month);
      final comparison = await repo.getComparisonWithLastMonth(year, month);
      final categories = await repo.getCategoryTotalsForMonth(year, month);
      final daily = await repo.getDailyTotalsForMonth(year, month);
      final top3 = await repo.getTopExpensesForMonth(year, month, limit: 3);
      final memberTotals = await repo.getMemberTotalsForMonth(year, month);

      if (mounted) {
        setState(() {
          _monthTotalVnd = total;
          _comparisonPercent = comparison;
          _categoryTotals = categories;
          _dailyTotals = daily;
          _topExpenses = top3;
          _memberTotals = memberTotals;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _exportCsv() async {
    setState(() => _isExporting = true);
    try {
      final user = ref.read(authStateProvider).value;
      await _exportService.exportAndShare(_selectedDate.year, _selectedDate.month, uid: user?.uid);
    } catch (e) {
      if (mounted) AppToast.showError(context, 'Lỗi xuất CSV: $e');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  int _daysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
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
    await _loadSummaryData(showLoading: false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(expenseUpdateSignalProvider, (_, _) {
      if (mounted) _loadSummaryData(showLoading: false);
    });
    ref.listen(ledgerUpdateSignalProvider, (_, _) {
      if (mounted) _loadSummaryData(showLoading: false);
    });
    ref.listen(activeLedgerIdProvider, (prev, next) {
      if (mounted && prev != next) _loadSummaryData();
    });
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeLedger = ref.watch(activeLedgerProvider).value;
    final isSharedLedger = activeLedger?.isShared ?? false;
    // R3 c: Bottom padding = floating tab bar height (88) + safe area + 16
    final bottomPadding = 88.0 + MediaQuery.of(context).padding.bottom + 16.0;

    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _onRefresh,
          child: ListView(
            key: const PageStorageKey('summary_screen_list'),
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

              // Header & Month Picker (T6 a: Wrap prevents horizontal overflow on small screens)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Text(
                    'Tổng kết chi tiêu',
                    style: AppTextStyles.title.copyWith(
                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: MonthPicker(
                      selectedMonth: _selectedDate,
                      onMonthChanged: (newDate) {
                        setState(() => _selectedDate = newDate);
                        _loadSummaryData();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (_isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(48),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_monthTotalVnd == 0)
                EmptyState(
                  title: 'Chưa có chi tiêu tháng ${_selectedDate.month}/${_selectedDate.year}',
                  subtitle: 'Ghi lại các khoản chi tiêu để xem biểu đồ và phân tích chi tiết.',
                  actionLabel: 'Chụp món đồ đầu tiên',
                  onAction: () => context.push('/camera'),
                )
              else ...[
                // Overview Card
                GlassCard(
                  borderRadius: 24,
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tổng chi tiêu tháng ${_selectedDate.month}',
                        style: AppTextStyles.captionMedium.copyWith(
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        MoneyFormat.format(_monthTotalVnd),
                        style: AppTextStyles.display.copyWith(
                          color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Comparison vs last month (Part 2.12 h & 4.8)
                      if (_comparisonPercent != null)
                        Row(
                          children: [
                            Icon(
                              _comparisonPercent! >= 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                              size: 16,
                              color: _comparisonPercent! >= 0
                                  ? (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                                  : (isDark ? AppColors.darkSuccess : AppColors.lightSuccess),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '${_comparisonPercent! >= 0 ? 'Tăng' : 'Giảm'} ${_comparisonPercent!.abs().toStringAsFixed(1)}% so với tháng trước',
                                style: AppTextStyles.caption.copyWith(
                                  color: _comparisonPercent! >= 0
                                      ? (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                                      : (isDark ? AppColors.darkSuccess : AppColors.lightSuccess),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        Text(
                          'Tháng đầu tiên ghi chép (không có dữ liệu tháng trước)',
                          style: AppTextStyles.caption.copyWith(
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Donut Chart Card (By Category)
                GlassCard(
                  borderRadius: 24,
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cơ cấu theo danh mục',
                        style: AppTextStyles.heading.copyWith(
                          color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Center(
                        child: SizedBox(
                          width: 200,
                          height: 200,
                          child: CustomPaint(
                            painter: _DonutChartPainter(
                              categoryTotals: _categoryTotals,
                              totalAmount: _monthTotalVnd,
                              categoryColors: _categoryColors,
                              isDark: isDark,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Category Legend
                      ..._categoryTotals.entries.map((entry) {
                        final cat = entry.key;
                        final amount = entry.value;
                        final percent = _monthTotalVnd > 0 ? (amount / _monthTotalVnd * 100) : 0.0;
                        final color = _categoryColors[cat] ?? const Color(0xFF64748B);

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  cat,
                                  style: AppTextStyles.body.copyWith(
                                    color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                '${percent.toStringAsFixed(1)}% (${MoneyFormat.format(amount)})',
                                style: AppTextStyles.caption.copyWith(
                                  color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Daily Bar Chart Card
                GlassCard(
                  borderRadius: 24,
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Chi tiêu theo ngày',
                            style: AppTextStyles.heading.copyWith(
                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                            ),
                          ),
                          Text(
                            'Ngày cao nhất được tô sáng',
                            style: AppTextStyles.caption.copyWith(
                              color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 160,
                        child: CustomPaint(
                          size: const Size(double.infinity, 160),
                          painter: _BarChartPainter(
                            dailyTotals: _dailyTotals,
                            daysInMonth: _daysInMonth(_selectedDate.year, _selectedDate.month),
                            accentColor: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                            highlightColor: const Color(0xFFF59E0B),
                            isDark: isDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Top 3 Biggest Expenses
                if (_topExpenses.isNotEmpty) ...[
                  SectionHeader(
                    title: 'Top 3 khoản chi lớn nhất',
                    totalAmountVnd: _topExpenses.fold(0, (sum, e) => sum + e.amountVnd),
                  ),
                  const SizedBox(height: 8),
                  ..._topExpenses.asMap().entries.map((entry) {
                    final index = entry.key + 1;
                    final exp = entry.value;

                    ImageProvider? thumbProvider;
                    if (exp.localThumbPath != null && File(exp.localThumbPath!).existsSync()) {
                      thumbProvider = FileImage(File(exp.localThumbPath!));
                    } else if (exp.thumbUrl != null && exp.thumbUrl!.isNotEmpty) {
                      thumbProvider = NetworkImage(exp.thumbUrl!);
                    }

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: (isDark ? Colors.white : Colors.black).withValues(alpha: isDark ? 0.05 : 0.04),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          // Rank badge
                          Container(
                            width: 28,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: index == 1
                                  ? const Color(0xFFF59E0B)
                                  : (isDark ? Colors.white24 : Colors.black12),
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '$index',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Thumbnail (cacheWidth: 128 per rule 4.10)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: thumbProvider != null
                                  ? Image(
                                      image: ResizeImage(thumbProvider, width: 128),
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Icon(Icons.image_not_supported_rounded, size: 24),
                                    )
                                  : const Icon(Icons.receipt_long_rounded, size: 24),
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Title and Category
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  exp.title,
                                  style: AppTextStyles.body.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  exp.category,
                                  style: AppTextStyles.caption.copyWith(
                                    color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Amount
                          Text(
                            MoneyFormat.format(exp.amountVnd),
                            style: AppTextStyles.heading.copyWith(
                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],

                // Per-member totals card (G8: "Ai chi bao nhiêu")
                if (isSharedLedger) ...[
                  const SizedBox(height: 20),
                  GlassCard(
                    borderRadius: 24,
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.groups_rounded,
                              size: 22,
                              color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Ai chi bao nhiêu',
                              style: AppTextStyles.heading.copyWith(
                                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Chi tiêu theo từng thành viên trong sổ chung tháng này.',
                          style: AppTextStyles.caption.copyWith(
                            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (_memberTotals.isEmpty)
                          Text(
                            'Chưa có dữ liệu chi tiêu trong tháng.',
                            style: AppTextStyles.caption.copyWith(
                              color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                            ),
                          )
                        else
                          ..._memberTotals.entries.map((entry) {
                            final name = entry.key;
                            final amount = entry.value;
                            final percent = _monthTotalVnd > 0 ? (amount / _monthTotalVnd) : 0.0;
                            final percentStr = (percent * 100).toStringAsFixed(1);
                            final initial = name.isNotEmpty ? name[0].toUpperCase() : 'T';

                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 26,
                                        height: 26,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Text(
                                          initial,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          name,
                                          style: AppTextStyles.bodyMedium.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        MoneyFormat.format(amount),
                                        style: AppTextStyles.body.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                          fontFeatures: const [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '($percentStr%)',
                                        style: AppTextStyles.caption.copyWith(
                                          color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: percent.clamp(0.0, 1.0),
                                      minHeight: 6,
                                      backgroundColor: isDark ? Colors.white12 : Colors.black12,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        isDark ? AppColors.darkAccent : AppColors.lightAccent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 28),

                // Export CSV Button (Part 4.9)
                PrimaryButton(
                  label: _isExporting ? 'Đang xuất CSV...' : 'Xuất file CSV',
                  icon: const Icon(Icons.file_download_outlined),
                  isLoading: _isExporting,
                  onPressed: _isExporting ? null : _exportCsv,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// CustomPainter for Donut Chart with Category colors
class _DonutChartPainter extends CustomPainter {
  final Map<String, int> categoryTotals;
  final int totalAmount;
  final Map<String, Color> categoryColors;
  final bool isDark;

  const _DonutChartPainter({
    required this.categoryTotals,
    required this.totalAmount,
    required this.categoryColors,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (totalAmount <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 32) / 2;
    const strokeWidth = 26.0;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    double startAngle = -math.pi / 2;

    for (final entry in categoryTotals.entries) {
      final sweepAngle = (entry.value / totalAmount) * 2 * math.pi;
      paint.color = categoryColors[entry.key] ?? const Color(0xFF64748B);

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        paint,
      );

      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) {
    return oldDelegate.totalAmount != totalAmount || oldDelegate.categoryTotals != categoryTotals;
  }
}

/// CustomPainter for Monthly Daily Bar Chart with highest day highlight
class _BarChartPainter extends CustomPainter {
  final Map<int, int> dailyTotals;
  final int daysInMonth;
  final Color accentColor;
  final Color highlightColor;
  final bool isDark;

  const _BarChartPainter({
    required this.dailyTotals,
    required this.daysInMonth,
    required this.accentColor,
    required this.highlightColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (daysInMonth <= 0) return;

    int maxDaily = 0;
    int maxDay = -1;
    for (final entry in dailyTotals.entries) {
      if (entry.value > maxDaily) {
        maxDaily = entry.value;
        maxDay = entry.key;
      }
    }

    final barWidth = (size.width / daysInMonth) - 2;
    final paint = Paint()..style = PaintingStyle.fill;

    for (int day = 1; day <= daysInMonth; day++) {
      final amount = dailyTotals[day] ?? 0;
      final x = (day - 1) * (barWidth + 2);

      final barHeight = maxDaily > 0 ? (amount / maxDaily) * (size.height - 24) : 4.0;
      final y = size.height - barHeight - 16;

      if (day == maxDay && amount > 0) {
        paint.color = highlightColor;
      } else if (amount > 0) {
        paint.color = accentColor.withValues(alpha: isDark ? 0.8 : 0.85);
      } else {
        paint.color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08);
      }

      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, math.max(barWidth, 2), math.max(barHeight, 4)),
        const Radius.circular(3),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter oldDelegate) {
    return oldDelegate.dailyTotals != dailyTotals || oldDelegate.daysInMonth != daysInMonth;
  }
}
