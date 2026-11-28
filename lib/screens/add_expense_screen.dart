import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/constants.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/local_db.dart';
import '../data/settings_store.dart';
import '../models/activity_log.dart';
import '../models/expense.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/photo_pipeline.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/date_format.dart';
import '../utils/validators.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/category_chip.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/date_time_picker_sheet.dart';
import '../widgets/glass_card.dart';
import '../widgets/glass_text_field.dart';
import '../widgets/gradient_background.dart';
import '../widgets/ledger_picker_sheet.dart';
import '../widgets/money_field.dart';

class AddExpenseScreen extends ConsumerStatefulWidget {
  final String rawImagePath;
  final int takenAtUtcMs;
  final double? lat;
  final double? lng;
  final String? address;

  const AddExpenseScreen({
    super.key,
    required this.rawImagePath,
    required this.takenAtUtcMs,
    this.lat,
    this.lng,
    this.address,
  });

  @override
  ConsumerState<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends ConsumerState<AddExpenseScreen> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  late TextEditingController _addressController;
  late TextEditingController _dateTimeController;
  late final String _initialAddress;

  int _amountVnd = 0;
  String _selectedCategory = AppConstants.defaultCategory;
  late int _takenAtUtcMs;

  String? _titleError;
  String? _amountError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _takenAtUtcMs = widget.takenAtUtcMs;

    String initialAddress = widget.address ?? '';
    if (initialAddress.isEmpty && widget.lat != null && widget.lng != null) {
      initialAddress = '${widget.lat!.toStringAsFixed(4)}, ${widget.lng!.toStringAsFixed(4)}';
    }
    _initialAddress = initialAddress;
    _addressController = TextEditingController(text: initialAddress);
    _dateTimeController = TextEditingController(
      text: AppDateFormat.formatDateTime(_takenAtUtcMs),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    _addressController.dispose();
    _dateTimeController.dispose();
    super.dispose();
  }

  bool get _hasChanges {
    return _titleController.text.trim().isNotEmpty ||
        _amountVnd > 0 ||
        _noteController.text.trim().isNotEmpty ||
        _selectedCategory != AppConstants.defaultCategory ||
        _addressController.text.trim() != _initialAddress ||
        _takenAtUtcMs != widget.takenAtUtcMs;
  }

  Future<bool> _confirmDiscard() async {
    if (!_hasChanges) return true;
    final discard = await ConfirmDialog.show(
      context,
      title: 'Hủy khoản chi này?',
      message: 'Dữ liệu chưa lưu sẽ mất.',
      confirmText: 'Hủy bỏ',
      cancelText: 'Ở lại',
      isDestructive: true,
    );
    return discard == true;
  }

  Future<void> _handleBackNavigation() async {
    if (await _confirmDiscard()) {
      if (mounted) {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        } else {
          context.go('/');
        }
      }
    }
  }

  Future<void> _pickDateTime() async {
    final currentLocal = DateTime.fromMillisecondsSinceEpoch(_takenAtUtcMs, isUtc: true).toLocal();

    final picked = await DateTimePickerSheet.show(
      context,
      initialDateTime: currentLocal,
      maximumDate: DateTime.now(),
    );

    if (picked != null && mounted) {
      setState(() {
        _takenAtUtcMs = picked.toUtc().millisecondsSinceEpoch;
        _dateTimeController.text = AppDateFormat.formatDateTime(_takenAtUtcMs);
      });
    }
  }

  Future<void> _saveExpense() async {
    final title = _titleController.text.trim();
    final titleErr = Validators.validateTitle(title);
    final amountErr = Validators.validateAmount(_amountVnd);

    setState(() {
      _titleError = titleErr;
      _amountError = amountErr;
    });

    if (titleErr != null || amountErr != null) {
      return;
    }

    setState(() => _isSaving = true);

    try {
      final settings = ref.read(settingsProvider);

      // Run photo pipeline (burn watermark, compress, create thumbnail, strip EXIF)
      String? localPhotoPath;
      String? localThumbPath;

      if (File(widget.rawImagePath).existsSync()) {
        final result = await PhotoPipeline.processPhoto(
          rawImagePath: widget.rawImagePath,
          takenAtUtcMs: _takenAtUtcMs,
          address: _addressController.text.trim().isNotEmpty ? _addressController.text.trim() : null,
          lat: widget.lat,
          lng: widget.lng,
          quality: settings.photoQuality,
        );
        localPhotoPath = result.photoPath;
        localThumbPath = result.thumbPath;
      }

      final user = ref.read(authStateProvider).value;
      final activeLedgerId = ref.read(activeLedgerIdProvider);
      final effectiveLedgerId = activeLedgerId.isNotEmpty
          ? activeLedgerId
          : (user != null ? 'personal_${user.uid}' : null);

      final expense = Expense.create(
        ownerUid: user?.uid,
        title: title,
        amountVnd: _amountVnd,
        category: _selectedCategory,
        note: _noteController.text.trim().isNotEmpty ? _noteController.text.trim() : null,
        takenAt: _takenAtUtcMs,
        lat: widget.lat,
        lng: widget.lng,
        address: _addressController.text.trim().isNotEmpty ? _addressController.text.trim() : null,
        localImagePath: localPhotoPath,
        localThumbPath: localThumbPath,
        ledgerId: effectiveLedgerId,
        createdBy: user?.uid,
        createdByName: user?.displayName ?? 'Tôi',
      );

      // Save to local SQLite database (Source of Truth - 3.1 & 3.4)
      final repo = ref.read(expenseRepositoryProvider);
      await repo.insert(expense);

      // Append-only activity log for shared ledger (G4)
      if (effectiveLedgerId != null && !effectiveLedgerId.startsWith('personal_')) {
        try {
          final log = ActivityLog.create(
            ledgerId: effectiveLedgerId,
            actorUid: user?.uid ?? '',
            actorName: user?.displayName ?? 'Tôi',
            action: 'expense_add',
            expenseId: expense.id,
            title: expense.title,
            amountVnd: expense.amountVnd,
          );
          final db = await LocalDb.database;
          await db.insert(LocalDb.tableActivityLogs, log.toMap());
        } catch (_) {}
      }

      // Task B3 N1 & N2: Cancel today's reminder & evaluate budget threshold
      final now = DateTime.now();
      final expenseDate = DateTime.fromMillisecondsSinceEpoch(expense.takenAt, isUtc: true).toLocal();

      if (expenseDate.year == now.year && expenseDate.month == now.month && expenseDate.day == now.day) {
        if (settings.notificationsEnabled && settings.dailyReminderEnabled) {
          try {
            await NotificationService.instance.scheduleDailyReminder(
              hour: settings.dailyReminderHour,
              minute: settings.dailyReminderMinute,
              hasExpenseToday: true,
            );
          } catch (e) {
            debugPrint('[NOTIFICATION] Error rescheduling daily reminder: $e');
          }
        }
      }

      if (settings.notificationsEnabled && settings.budgetAlertsEnabled) {
        try {
          final currentMonthStr = '${now.year}-${now.month.toString().padLeft(2, '0')}';
          final monthTotal = await repo.getTotalForMonth(now.year, now.month);
          final lastThreshold = (settings.lastBudgetAlertMonth == currentMonthStr)
              ? settings.lastBudgetAlertThreshold
              : 0;
          final alertedThreshold = await NotificationService.instance.checkBudgetThreshold(
            monthTotalVnd: monthTotal,
            budgetVnd: settings.monthlyBudgetVnd,
            lastAlertedThreshold: lastThreshold,
          );
          if (alertedThreshold != null) {
            await ref.read(settingsProvider.notifier).setLastBudgetAlert(alertedThreshold, currentMonthStr);
          }
        } catch (e) {
          debugPrint('[NOTIFICATION] Error checking budget alert: $e');
        }
      }

      if (mounted) {
        final activeLedger = ref.read(activeLedgerProvider).value;
        final ledgerName = activeLedger?.name ?? 'Sổ cá nhân';
        AppToast.showSuccess(context, 'Đã lưu vào sổ $ledgerName');
        // Return to main list screen
        context.go('/');
      }
    } catch (e) {
      debugPrint('Save expense error: $e');
      if (mounted) {
        AppToast.showError(context, 'Lỗi khi lưu: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeLedger = ref.watch(activeLedgerProvider).value;
    final ledgerName = activeLedger?.name ?? 'Sổ cá nhân';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleBackNavigation();
      },
      child: Scaffold(
        extendBody: true,
        body: GradientBackground(
          child: SafeArea(
            child: Column(
              children: [
                // Top Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      IconButton(
                        key: const Key('add_expense_back_button'),
                        icon: const Icon(Icons.arrow_back_rounded),
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                        padding: const EdgeInsets.all(12),
                        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                        onPressed: _handleBackNavigation,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Thêm khoản chi',
                        style: AppTextStyles.title.copyWith(
                          color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                        ),
                      ),
                    ],
                  ),
                ),

                // Scrollable Form content (stays usable with keyboard open - 2.12 d)
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Target Ledger Indicator (T3)
                      InkWell(
                        key: const Key('add_expense_target_ledger_selector'),
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (_) => const LedgerPickerSheet(),
                          );
                        },
                        child: GlassCard(
                          borderRadius: 16,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              Icon(
                                activeLedger?.isShared == true
                                    ? Icons.groups_rounded
                                    : Icons.person_outline_rounded,
                                size: 18,
                                color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Ghi vào: $ledgerName',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? AppColors.darkTextPrimary
                                        : AppColors.lightTextPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                'Đổi',
                                style: AppTextStyles.caption.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Photo Preview with Watermark & "Chụp lại" button (2.12 d)
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: SizedBox(
                              width: double.infinity,
                              height: 220,
                              child: File(widget.rawImagePath).existsSync()
                                  ? Image.file(
                                      File(widget.rawImagePath),
                                      fit: BoxFit.cover,
                                    )
                                  : Container(
                                      color: isDark ? const Color(0x33FFFFFF) : const Color(0x1F0F172A),
                                      child: const Icon(Icons.image_outlined, size: 48, color: Colors.white60),
                                    ),
                            ),
                          ),
                          // Live overlay badge preview
                          Positioned(
                            bottom: 12,
                            left: 12,
                            right: 80,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${AppDateFormat.formatDateTime(_takenAtUtcMs)}\n${_addressController.text.isNotEmpty ? _addressController.text : "Không có vị trí"}',
                                style: AppTextStyles.caption.copyWith(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                          // "Chụp lại" Button
                          Positioned(
                            top: 12,
                            right: 12,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: _handleBackNavigation,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.refresh_rounded, color: Colors.white, size: 16),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Chụp lại',
                                          style: AppTextStyles.caption.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // "Tên món đồ" Field
                      GlassTextField(
                        controller: _titleController,
                        labelText: 'Tên món đồ',
                        hintText: 'Ví dụ: Cơm trưa, Cà phê, Siêu thị...',
                        errorText: _titleError,
                        prefixIcon: const Icon(Icons.shopping_bag_outlined, size: 20),
                        onChanged: (_) {
                          if (_titleError != null) setState(() => _titleError = null);
                        },
                      ),
                      const SizedBox(height: 16),

                      // "Số tiền" (MoneyField)
                      Text(
                        'Số tiền',
                        style: AppTextStyles.captionMedium.copyWith(
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      MoneyField(
                        initialAmount: _amountVnd,
                        errorText: _amountError,
                        onAmountChanged: (amt) {
                          _amountVnd = amt;
                          if (_amountError != null) setState(() => _amountError = null);
                        },
                      ),
                      const SizedBox(height: 20),

                      // Category Chips
                      Text(
                        'Danh mục',
                        style: AppTextStyles.captionMedium.copyWith(
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: AppConstants.categories.map((cat) {
                          return CategoryChip(
                            label: cat,
                            isSelected: _selectedCategory == cat,
                            onSelected: (selected) {
                              if (selected) setState(() => _selectedCategory = cat);
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 20),

                      // "Ngày giờ" Field (editable, auto-filled)
                      GlassTextField(
                        readOnly: true,
                        labelText: 'Ngày giờ',
                        controller: _dateTimeController,
                        prefixIcon: const Icon(Icons.calendar_today_rounded, size: 18),
                        suffixIcon: const Icon(Icons.edit_calendar_rounded, size: 18),
                        onTap: _pickDateTime,
                      ),
                      const SizedBox(height: 16),

                      // "Địa điểm" Field (auto-filled, editable text)
                      GlassTextField(
                        controller: _addressController,
                        labelText: 'Địa điểm',
                        hintText: 'Nhập địa điểm hoặc tọa độ...',
                        prefixIcon: const Icon(Icons.location_on_outlined, size: 20),
                      ),
                      const SizedBox(height: 16),

                      // "Ghi chú" Field (multiline, optional)
                      GlassTextField(
                        controller: _noteController,
                        labelText: 'Ghi chú',
                        hintText: 'Thêm ghi chú (không bắt buộc)',
                        maxLines: 3,
                        keyboardType: TextInputType.multiline,
                        prefixIcon: const Icon(Icons.notes_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
              ),

              // Sticky Bottom Action Panel
              GlassCard(
                borderRadius: 28,
                useBlur: true,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PrimaryButton(
                      label: 'Lưu khoản chi',
                      isLoading: _isSaving,
                      onPressed: _saveExpense,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Sẽ tự đồng bộ khi có mạng',
                      style: AppTextStyles.overline.copyWith(
                        color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
}

