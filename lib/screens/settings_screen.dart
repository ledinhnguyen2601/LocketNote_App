import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../config/secrets.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/parcel_providers.dart';
import '../data/settings_store.dart';
import '../models/app_settings.dart';
import '../models/ledger.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/ledger_service.dart';
import '../services/notification_service.dart';
import '../services/sync_engine.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../theme/theme_provider.dart';
import '../utils/date_format.dart';
import '../utils/money_format.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';
import '../widgets/money_field.dart';
import 'sync_sheet.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isSyncing = false;
  bool _isDiagnosticsExpanded = false;
  String _versionString = 'v1.1.0 (Build 2)';
  int _pendingCount = 0;
  int _failedCount = 0;
  String _networkType = 'Đang kiểm tra...';
  String _lastSyncError = 'Không có lỗi';
  String _lastAuthError = 'Không có lỗi';
  bool _firebaseConnected = false;
  DateTime? _nextReminderTime;

  @override
  void initState() {
    super.initState();
    _loadAppInfo();
    _loadDiagnostics();
    _refreshNextReminderTime();
  }

  Future<void> _refreshNextReminderTime() async {
    final nextTime = await NotificationService.instance.getNextDailyReminderTime();
    if (mounted) {
      setState(() => _nextReminderTime = nextTime);
    }
  }

  Future<void> _loadAppInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() {
          _versionString = 'v${info.version} (Build ${info.buildNumber})';
        });
      }
    } catch (_) {}
  }

  Future<void> _loadDiagnostics() async {
    try {
      final user = ref.read(authStateProvider).value;
      final repo = ref.read(expenseRepositoryProvider);
      int pCount = 0;
      int fCount = 0;
      String? syncErr;

      if (user != null) {
        final counts = await repo.getSyncDiagnosticsCounts(uid: user.uid);
        pCount = counts.pendingCount;
        fCount = counts.failedCount;
        syncErr = counts.lastSyncError;
      }

      final conn = await Connectivity().checkConnectivity();
      String netStr = 'Không có mạng';
      if (conn.contains(ConnectivityResult.wifi)) {
        netStr = 'Wi-Fi';
      } else if (conn.contains(ConnectivityResult.mobile)) {
        netStr = '4G / 5G';
      }

      final syncEngine = ref.read(syncEngineProvider);
      final lastErr = syncErr ?? syncEngine.currentStatus.lastError ?? 'Không có lỗi';
      final authService = ref.read(authServiceProvider);
      final lastAuthErr = authService.lastAuthError ?? 'Không có lỗi';
      final fbConnected = Firebase.apps.isNotEmpty;

      if (mounted) {
        setState(() {
          _pendingCount = pCount;
          _failedCount = fCount;
          _networkType = netStr;
          _lastSyncError = lastErr;
          _lastAuthError = lastAuthErr;
          _firebaseConnected = fbConnected;
        });
      }
    } catch (_) {}
  }

  Future<void> _checkLedgerPermissions() async {
    final user = ref.read(authStateProvider).value;
    if (user == null) {
      AppToast.showInfo(context, 'Vui lòng đăng nhập để kiểm tra quyền sổ');
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator.adaptive()),
    );

    try {
      final ledgerService = ref.read(ledgerServiceProvider);
      final firestoreService = ref.read(firestoreServiceProvider);
      final ledgers = await ledgerService.getLocalUserLedgers(user.uid);
      if (ledgers.isEmpty) {
        ledgers.add(Ledger.personal(uid: user.uid, displayName: user.displayName ?? 'Tôi'));
      }

      final List<LedgerAccessStatus> results = [];
      for (final ledger in ledgers) {
        final status = await firestoreService.checkLedgerAccess(ledger.id);
        results.add(status);
      }

      if (mounted) {
        Navigator.of(context).pop(); // Dismiss loading
        showDialog(
          context: context,
          builder: (ctx) {
            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: const Text('Kiểm tra quyền sổ'),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: results.length,
                  separatorBuilder: (_, _) => const Divider(height: 16),
                  itemBuilder: (_, index) {
                    final res = results[index];
                    final ledgerName = ledgers[index].name.isNotEmpty
                        ? ledgers[index].name
                        : (ledgers[index].isPersonal ? 'Sổ cá nhân' : ledgers[index].id);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              res.isSuccess ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                              size: 18,
                              color: res.isSuccess
                                  ? (isDark ? AppColors.darkSuccess : AppColors.lightSuccess)
                                  : (isDark ? AppColors.darkDanger : AppColors.lightDanger),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                ledgerName,
                                style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tài liệu sổ: ${res.hasLedgerAccess ? "Hợp lệ" : (res.ledgerError ?? "Không có quyền")}',
                          style: AppTextStyles.caption.copyWith(
                            color: res.hasLedgerAccess
                                ? (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary)
                                : (isDark ? AppColors.darkDanger : AppColors.lightDanger),
                          ),
                        ),
                        Text(
                          'Khoản chi: ${res.hasExpenseAccess ? "Hợp lệ" : (res.expenseError ?? "Không có quyền")}',
                          style: AppTextStyles.caption.copyWith(
                            color: res.hasExpenseAccess
                                ? (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary)
                                : (isDark ? AppColors.darkDanger : AppColors.lightDanger),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Đóng'),
                ),
              ],
            );
          },
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop(); // Dismiss loading
        AppToast.showError(context, 'Lỗi khi kiểm tra quyền sổ: $e');
      }
    }
  }

  void _showBudgetDialog(int currentBudget) {
    int newBudget = currentBudget;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;

            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: Text(
                'Ngân sách hàng tháng',
                style: AppTextStyles.heading.copyWith(
                  color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Đặt hạn mức chi tiêu mỗi tháng để nhận cảnh báo khi vượt 80% hoặc 100%.',
                    style: AppTextStyles.caption.copyWith(
                      color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  MoneyField(
                    initialAmount: currentBudget,
                    onAmountChanged: (val) {
                      newBudget = val;
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(
                    'Hủy',
                    style: TextStyle(color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary),
                  ),
                ),
                PrimaryButton(
                  label: 'Lưu',
                  onPressed: () async {
                    if (newBudget > 0) {
                      await ref.read(settingsProvider.notifier).setMonthlyBudget(newBudget);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      if (mounted) AppToast.showSuccess(context, 'Đã cập nhật ngân sách');
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _handleSignOut() async {
    final user = ref.read(authStateProvider).value;
    final repo = ref.read(expenseRepositoryProvider);
    final unsyncedCount = await repo.getPendingSyncCount(uid: user?.uid);

    if (!mounted) return;

    if (unsyncedCount > 0) {
      final confirmed = await ConfirmDialog.show(
        context,
        title: 'Cảnh báo đăng xuất',
        message: 'Còn $unsyncedCount khoản chưa đồng bộ lên đám mây. Dữ liệu chưa đồng bộ vẫn được lưu an toàn trên máy và sẽ tự động đồng bộ khi bạn đăng nhập lại. Bạn có chắc chắn muốn đăng xuất?',
        confirmText: 'Vẫn đăng xuất',
        cancelText: 'Hủy',
        isDestructive: true,
      );
      if (confirmed == true && mounted) {
        await ref.read(authServiceProvider).signOut();
      }
    } else {
      final confirmed = await ConfirmDialog.show(
        context,
        title: 'Đăng xuất',
        message: 'Bạn có chắc chắn muốn đăng xuất khỏi tài khoản?',
        confirmText: 'Đăng xuất',
        cancelText: 'Hủy',
        isDestructive: true,
      );
      if (confirmed == true && mounted) {
        await ref.read(authServiceProvider).signOut();
      }
    }
  }

  Future<void> _handleWipeParcelData() async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Xóa dữ liệu đơn hàng?',
      message: 'Toàn bộ danh sách đơn hàng đã lưu và ảnh kiện hàng trên máy sẽ bị xóa vĩnh viễn. Hành động này không thể hoàn tác.',
      confirmText: 'Xóa toàn bộ',
      cancelText: 'Hủy',
      isDestructive: true,
    );

    if (confirmed == true && mounted) {
      try {
        await ref.read(parcelRepositoryProvider).wipeAllParcelData();
        if (mounted) {
          AppToast.showSuccess(context, 'Đã xóa toàn bộ dữ liệu đơn hàng thành công');
        }
      } catch (e) {
        if (mounted) {
          AppToast.showError(context, 'Lỗi khi xóa dữ liệu: $e');
        }
      }
    }
  }

  Future<void> _triggerSyncNow() async {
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
    final user = ref.read(authStateProvider).value;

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
    }
  }

  Future<void> _pickReminderTime(BuildContext context) async {
    final settings = ref.read(settingsProvider);
    DateTime tempTime = DateTime(2026, 1, 1, settings.dailyReminderHour, settings.dailyReminderMinute);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text('Hủy', style: TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
                  ),
                  Text('Giờ nhắc hằng ngày', style: AppTextStyles.heading.copyWith(color: isDark ? Colors.white : Colors.black)),
                  TextButton(
                    onPressed: () async {
                      final nav = Navigator.of(ctx);
                      await ref.read(settingsProvider.notifier).setDailyReminderTime(tempTime.hour, tempTime.minute);
                      nav.pop();
                      if (mounted) {
                        final repo = ref.read(expenseRepositoryProvider);
                        final todayExp = await repo.getExpensesForToday();
                        await NotificationService.instance.scheduleDailyReminder(
                          hour: tempTime.hour,
                          minute: tempTime.minute,
                          hasExpenseToday: todayExp.isNotEmpty,
                        );
                        await _refreshNextReminderTime();
                        if (context.mounted) {
                          AppToast.showSuccess(context, 'Đã cập nhật giờ nhắc nhở');
                        }
                      }
                    },
                    child: Text('Xong', style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(ctx).colorScheme.primary)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 200,
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.time,
                  use24hFormat: true,
                  initialDateTime: tempTime,
                  onDateTimeChanged: (val) => tempTime = val,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showColorOsHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text(
            'Nhắc nhở trên ColorOS / Oppo',
            style: AppTextStyles.heading.copyWith(color: isDark ? Colors.white : Colors.black),
          ),
          content: Text(
            'Hệ điều hành ColorOS (Oppo / Realme / OnePlus) có cơ chế tiết kiệm pin rất nghiêm ngặt, có thể chặn thông báo khi tắt màn hình.\n\n'
            'Để nhận nhắc nhở đúng giờ:\n'
            '1. Vào Cài đặt máy > Ứng dụng > Quản lý ứng dụng > Locket Note.\n'
            '2. Bật "Tự khởi chạy" (Auto-start).\n'
            '3. Tại mục "Tiêu thụ pin" chọn "Không hạn chế" (Unrestricted).\n'
            '4. Khóa ứng dụng trong màn hình Đa nhiệm (Recent apps).',
            style: AppTextStyles.body.copyWith(
              color: isDark ? Colors.white70 : Colors.black87,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Đã hiểu', style: TextStyle(color: Theme.of(ctx).colorScheme.primary, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(expenseUpdateSignalProvider, (_, _) {
      if (mounted) _loadDiagnostics();
    });
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final authState = ref.watch(authStateProvider);
    final user = authState.value;
    final settings = ref.watch(settingsProvider);
    final themeMode = ref.watch(themeModeProvider);

    final lastSyncText = settings.lastSyncAt != null
        ? AppDateFormat.formatDateTime(settings.lastSyncAt!)
        : 'Chưa đồng bộ lần nào';
    final bottomPadding = MediaQuery.of(context).padding.bottom + 32.0;

    return Scaffold(
      extendBody: true,
      body: GradientBackground(
        child: SafeArea(
          bottom: false,
          child: ListView(
            key: const PageStorageKey('settings_screen_list'),
            padding: EdgeInsets.fromLTRB(20, 12, 20, bottomPadding),
            children: [
              // Header with visible back button (min 48x48) (G12.2, G12.7)
              Row(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded),
                      tooltip: 'Quay lại',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Cá nhân & Cài đặt',
                      style: AppTextStyles.title.copyWith(
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

            // User Profile Card
            GlassCard(
              borderRadius: 24,
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                    backgroundImage: user?.photoUrl != null ? NetworkImage(user!.photoUrl!) : null,
                    child: user?.photoUrl == null
                        ? Text(
                            (user?.displayName ?? 'U').substring(0, 1).toUpperCase(),
                            style: AppTextStyles.title.copyWith(color: Colors.white),
                          )
                        : null,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.displayName ?? 'Người dùng',
                          style: AppTextStyles.heading.copyWith(
                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          user?.email ?? 'Chưa đăng nhập',
                          style: AppTextStyles.caption.copyWith(
                            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Theme Selection (Part 2.12 i)
            GlassCard(
              borderRadius: 24,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Giao diện',
                    style: AppTextStyles.heading.copyWith(
                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tùy chỉnh chế độ hiển thị sáng tối liquid glass',
                    style: AppTextStyles.caption.copyWith(
                      color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _buildThemeOption(
                        label: 'Sáng',
                        icon: Icons.light_mode_rounded,
                        mode: ThemeMode.light,
                        currentMode: themeMode,
                      ),
                      const SizedBox(width: 8),
                      _buildThemeOption(
                        label: 'Tối',
                        icon: Icons.dark_mode_rounded,
                        mode: ThemeMode.dark,
                        currentMode: themeMode,
                      ),
                      const SizedBox(width: 8),
                      _buildThemeOption(
                        label: 'Hệ thống',
                        icon: Icons.brightness_auto_rounded,
                        mode: ThemeMode.system,
                        currentMode: themeMode,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Sổ chi tiêu của tôi (Phase C: G1, G3, G8)
            Builder(
              builder: (ctx) {
                final activeLedger = ref.watch(activeLedgerProvider).value;
                final pendingDeleteCount = ref.watch(activePendingDeleteRequestsCountProvider).value ?? 0;
                final ledgerName = activeLedger?.name.isNotEmpty == true
                    ? activeLedger!.name
                    : 'Sổ cá nhân';
                final isShared = activeLedger?.isShared ?? false;

                return GlassCard(
                  borderRadius: 24,
                  padding: const EdgeInsets.all(20),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => context.push('/ledgers'),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: (isDark ? AppColors.darkAccent : AppColors.lightAccent)
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            isShared ? Icons.groups_rounded : Icons.person_rounded,
                            color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 14),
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
                                    'Sổ chi tiêu của tôi',
                                    style: AppTextStyles.body.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                    ),
                                  ),
                                  if (pendingDeleteCount > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '$pendingDeleteCount yêu cầu xóa',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$ledgerName · Bấm để đổi hoặc quản lý sổ',
                                style: AppTextStyles.caption.copyWith(
                                  color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),

            // Monthly Budget (Part 2.12 i)
            GlassCard(
              borderRadius: 24,
              padding: const EdgeInsets.all(20),
              child: InkWell(
                onTap: () => _showBudgetDialog(settings.monthlyBudgetVnd),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: (isDark ? AppColors.darkAccent : AppColors.lightAccent).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.account_balance_wallet_rounded,
                        color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hạn mức ngân sách tháng',
                            style: AppTextStyles.body.copyWith(
                              fontWeight: FontWeight.w600,
                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            MoneyFormat.format(settings.monthlyBudgetVnd),
                            style: AppTextStyles.caption.copyWith(
                              color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Photo Quality (Part 2.12 i & 4.2)
            GlassCard(
              borderRadius: 24,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Chất lượng ảnh chụp',
                    style: AppTextStyles.heading.copyWith(
                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Điều chỉnh độ phân giải và dung lượng lưu trữ ảnh',
                    style: AppTextStyles.caption.copyWith(
                      color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildQualityRadio(
                    title: 'Tiết kiệm (960px, JPEG q60)',
                    subtitle: 'Tối ưu dung lượng bộ nhớ máy và mạng',
                    quality: PhotoQuality.saving,
                    current: settings.photoQuality,
                    isDark: isDark,
                  ),
                  _buildQualityRadio(
                    title: 'Cân bằng (1280px, JPEG q70)',
                    subtitle: 'Khuyến nghị cho hầu hết thiết bị',
                    quality: PhotoQuality.balanced,
                    current: settings.photoQuality,
                    isDark: isDark,
                  ),
                  _buildQualityRadio(
                    title: 'Cao (1600px, JPEG q80)',
                    subtitle: 'Độ chi tiết cao nhất cho hóa đơn',
                    quality: PhotoQuality.high,
                    current: settings.photoQuality,
                    isDark: isDark,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Sync Information & Controls (Part 2.12 i)
            GlassCard(
              borderRadius: 24,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Đồng bộ dữ liệu',
                    style: AppTextStyles.heading.copyWith(
                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Lần gần nhất: $lastSyncText',
                    style: AppTextStyles.caption.copyWith(
                      color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Material(
                    color: Colors.transparent,
                    child: SwitchListTile.adaptive(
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
                  ),
                  Material(
                    color: Colors.transparent,
                    child: SwitchListTile.adaptive(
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
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: PrimaryButton(
                          label: _isSyncing ? 'Đang đồng bộ...' : 'Đồng bộ ngay',
                          icon: const Icon(Icons.sync_rounded),
                          isLoading: _isSyncing,
                          onPressed: _isSyncing ? null : _triggerSyncNow,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SecondaryButton(
                          label: 'Chi tiết',
                          icon: const Icon(Icons.list_alt_rounded),
                          onPressed: () => SyncSheet.show(context),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // Section: Thông báo (Task B3)
            Text(
              'Thông báo',
              style: AppTextStyles.heading.copyWith(
                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              borderRadius: 24,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Bật thông báo',
                        style: AppTextStyles.body.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                        ),
                      ),
                      subtitle: Text(
                        'Nhận nhắc nhở ghi chép và cảnh báo ngân sách',
                        style: AppTextStyles.caption.copyWith(
                          color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                        ),
                      ),
                      value: settings.notificationsEnabled,
                      onChanged: (val) async {
                        if (val) {
                          final granted = await NotificationService.instance.requestPermissionWithExplanation(context);
                          if (!granted && context.mounted) {
                            AppToast.showInfo(context, 'Chưa được cấp quyền thông báo');
                          }
                        }
                        ref.read(settingsProvider.notifier).setNotificationsEnabled(val);
                        if (val) {
                          if (settings.dailyReminderEnabled) {
                            final todayExp = await ref.read(expenseRepositoryProvider).getExpensesForToday();
                            await NotificationService.instance.scheduleDailyReminder(
                              hour: settings.dailyReminderHour,
                              minute: settings.dailyReminderMinute,
                              hasExpenseToday: todayExp.isNotEmpty,
                            );
                          }
                          if (settings.monthEndReminderEnabled) {
                            await NotificationService.instance.scheduleMonthEndReminder();
                          }
                        } else {
                          await NotificationService.instance.cancelDailyReminder();
                        }
                        await _refreshNextReminderTime();
                      },
                    ),
                  ),
                  if (settings.notificationsEnabled) ...[
                    const Divider(height: 24),
                    Material(
                      color: Colors.transparent,
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Nhắc nhở hằng ngày',
                          style: AppTextStyles.body.copyWith(
                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                          ),
                        ),
                        subtitle: Text(
                          'Nhắc "Hôm nay bạn đã ghi chi tiêu chưa?"',
                          style: AppTextStyles.caption.copyWith(
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                          ),
                        ),
                        value: settings.dailyReminderEnabled,
                        onChanged: (val) async {
                          ref.read(settingsProvider.notifier).setDailyReminderEnabled(val);
                          if (!val) {
                            await NotificationService.instance.cancelDailyReminder();
                          } else {
                            final todayExp = await ref.read(expenseRepositoryProvider).getExpensesForToday();
                            await NotificationService.instance.scheduleDailyReminder(
                              hour: settings.dailyReminderHour,
                              minute: settings.dailyReminderMinute,
                              hasExpenseToday: todayExp.isNotEmpty,
                            );
                          }
                          await _refreshNextReminderTime();
                        },
                      ),
                    ),
                    if (settings.dailyReminderEnabled)
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _pickReminderTime(context),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Giờ nhắc hằng ngày',
                                style: AppTextStyles.body.copyWith(
                                  color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${settings.dailyReminderHour.toString().padLeft(2, '0')}:${settings.dailyReminderMinute.toString().padLeft(2, '0')}',
                                  style: AppTextStyles.body.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Material(
                      color: Colors.transparent,
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Cảnh báo ngân sách',
                          style: AppTextStyles.body.copyWith(
                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                          ),
                        ),
                        subtitle: Text(
                          'Thông báo khi chi tiêu chạm 80% và 100% hạn mức tháng',
                          style: AppTextStyles.caption.copyWith(
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                          ),
                        ),
                        value: settings.budgetAlertsEnabled,
                        onChanged: (val) {
                          ref.read(settingsProvider.notifier).setBudgetAlertsEnabled(val);
                        },
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Cảnh báo lỗi đồng bộ',
                          style: AppTextStyles.body.copyWith(
                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                          ),
                        ),
                        subtitle: Text(
                          'Thông báo khi bản ghi lỗi quá 5 lần (tối đa 1 lần/ngày)',
                          style: AppTextStyles.caption.copyWith(
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                          ),
                        ),
                        value: settings.syncAlertsEnabled,
                        onChanged: (val) {
                          ref.read(settingsProvider.notifier).setSyncAlertsEnabled(val);
                        },
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Nhắc nhở cuối tháng',
                          style: AppTextStyles.body.copyWith(
                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                          ),
                        ),
                        subtitle: Text(
                          'Nhắc tổng kết chi tiêu vào 20:00 ngày cuối tháng',
                          style: AppTextStyles.caption.copyWith(
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                          ),
                        ),
                        value: settings.monthEndReminderEnabled,
                        onChanged: (val) {
                          ref.read(settingsProvider.notifier).setMonthEndReminderEnabled(val);
                          if (val) {
                            NotificationService.instance.scheduleMonthEndReminder();
                          }
                        },
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Cảnh báo yêu cầu xóa sổ nhóm',
                          style: AppTextStyles.body.copyWith(
                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                          ),
                        ),
                        subtitle: Text(
                          'Kiểm tra định kỳ 30 phút khi là trưởng sổ và báo khi có yêu cầu xóa mới. (Lưu ý: ColorOS/Oppo và chế độ tiết kiệm pin có thể trì hoãn tác vụ ngầm khi tắt màn hình).',
                          style: AppTextStyles.caption.copyWith(
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                          ),
                        ),
                        value: settings.groupDeleteAlertEnabled,
                        onChanged: (val) {
                          ref.read(settingsProvider.notifier).setGroupDeleteAlertEnabled(val);
                        },
                      ),
                    ),
                    const Divider(height: 24),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        _nextReminderTime != null
                            ? 'Thông báo kế tiếp: ${AppDateFormat.formatDateTime(_nextReminderTime!.toUtc().millisecondsSinceEpoch)}'
                            : 'Thông báo kế tiếp: Chưa có lịch hẹn',
                        style: AppTextStyles.caption.copyWith(
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    SecondaryButton(
                      label: 'Gửi thông báo thử ngay',
                      icon: const Icon(Icons.notifications_active_outlined, size: 18),
                      onPressed: () async {
                        try {
                          await NotificationService.instance.showTestNotificationNow();
                          if (context.mounted) {
                            AppToast.showSuccess(context, 'Đã gửi thông báo thử');
                          }
                        } catch (e) {
                          if (context.mounted) {
                            AppToast.showError(context, 'Không thể gửi thông báo: $e');
                          }
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    SecondaryButton(
                      label: 'Hẹn thử sau 1 phút',
                      icon: const Icon(Icons.schedule_rounded, size: 18),
                      onPressed: () async {
                        try {
                          await NotificationService.instance.scheduleTestInOneMinute();
                          if (context.mounted) {
                            AppToast.showSuccess(context, 'Đã hẹn thông báo sau 1 phút');
                          }
                        } catch (e) {
                          if (context.mounted) {
                            AppToast.showError(context, 'Không thể hẹn thông báo: $e');
                          }
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: SecondaryButton(
                            label: 'Cài đặt hệ thống',
                            icon: const Icon(Icons.settings_outlined, size: 18),
                            onPressed: () => openAppSettings(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: Icon(Icons.help_outline_rounded, color: isDark ? Colors.white70 : Colors.black54),
                          tooltip: 'Trợ giúp ColorOS / Oppo',
                          onPressed: () => _showColorOsHelpDialog(context),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Xóa dữ liệu đơn hàng (Phase E: P2 Privacy Data Wipe)
            GlassCard(
              borderRadius: 24,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: (isDark ? AppColors.darkDanger : AppColors.lightDanger).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.delete_sweep_rounded,
                          color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Dữ liệu đơn hàng',
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.w600,
                                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Đơn hàng & ảnh quét chỉ lưu cục bộ trên máy',
                              style: AppTextStyles.caption.copyWith(
                                color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SecondaryButton(
                    label: 'Xóa dữ liệu đơn hàng',
                    icon: const Icon(Icons.delete_forever_rounded, color: Colors.red),
                    onPressed: _handleWipeParcelData,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Sign Out Button (Part 2.12 i)
            SecondaryButton(
              label: 'Đăng xuất',
              icon: const Icon(Icons.logout_rounded),
              onPressed: _handleSignOut,
            ),
            const SizedBox(height: 20),

            // Version info footer (T7 a: Read dynamically from app package)
            Center(
              child: Text(
                'Locket Note $_versionString · Offline-first Photo Spending Journal',
                style: AppTextStyles.caption.copyWith(
                  color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 16),

            // Collapsible Diagnostics Card (T7 b)
            GlassCard(
              borderRadius: 20,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      setState(() => _isDiagnosticsExpanded = !_isDiagnosticsExpanded);
                      if (_isDiagnosticsExpanded) _loadDiagnostics();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Icon(
                            Icons.monitor_heart_outlined,
                            size: 20,
                            color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Chẩn đoán kết nối',
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.w600,
                                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                              ),
                            ),
                          ),
                          Icon(
                            _isDiagnosticsExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_isDiagnosticsExpanded) ...[
                    const SizedBox(height: 12),
                    Divider(
                      height: 1,
                      color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08),
                    ),
                    const SizedBox(height: 12),
                    _buildDiagnosticRow(
                      label: 'Phiên bản:',
                      value: _versionString,
                      isDark: isDark,
                    ),
                    _buildDiagnosticRow(
                      label: 'Firebase:',
                      value: _firebaseConnected ? 'Đã kết nối' : 'Chưa cấu hình',
                      valueColor: _firebaseConnected
                          ? (isDark ? AppColors.darkSuccess : AppColors.lightSuccess)
                          : (isDark ? AppColors.darkDanger : AppColors.lightDanger),
                      isDark: isDark,
                    ),
                    _buildDiagnosticRow(
                      label: 'Tài khoản:',
                      value: user?.email ?? 'Chưa đăng nhập',
                      isDark: isDark,
                    ),
                    _buildDiagnosticRow(
                      label: 'Mạng kết nối:',
                      value: _networkType,
                      isDark: isDark,
                    ),
                    _buildDiagnosticRow(
                      label: 'Hàng đợi đồng bộ:',
                      value: '$_pendingCount chờ / $_failedCount lỗi',
                      isDark: isDark,
                    ),
                    _buildDiagnosticRow(
                      label: 'Lỗi đồng bộ gần nhất:',
                      value: _lastSyncError,
                      valueColor: _lastSyncError != 'Không có lỗi'
                          ? (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                          : null,
                      isDark: isDark,
                    ),
                    _buildDiagnosticRow(
                      label: 'Lỗi đăng nhập gần nhất:',
                      value: _lastAuthError,
                      valueColor: _lastAuthError != 'Không có lỗi'
                          ? (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                          : null,
                      isDark: isDark,
                    ),
                    _buildDiagnosticRow(
                      label: 'Google Client ID:',
                      value: AppSecrets.hasGoogleServerClientId ? 'Đã cấu hình' : 'Chưa cấu hình',
                      valueColor: AppSecrets.hasGoogleServerClientId
                          ? (isDark ? AppColors.darkSuccess : AppColors.lightSuccess)
                          : (isDark ? AppColors.darkDanger : AppColors.lightDanger),
                      isDark: isDark,
                    ),
                    _buildDiagnosticRow(
                      label: 'Khóa imgBB API:',
                      value: AppSecrets.hasImgbbApiKey ? 'Đã cấu hình' : 'Chưa cấu hình',
                      valueColor: AppSecrets.hasImgbbApiKey
                          ? (isDark ? AppColors.darkSuccess : AppColors.lightSuccess)
                          : (isDark ? AppColors.darkDanger : AppColors.lightDanger),
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const Key('btn_check_ledger_permissions'),
                        onPressed: _checkLedgerPermissions,
                        icon: const Icon(Icons.shield_outlined, size: 18),
                        label: const Text('Kiểm tra quyền sổ'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

  Widget _buildDiagnosticRow({
    required String label,
    required String value,
    Color? valueColor,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: AppTextStyles.caption.copyWith(
                color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTextStyles.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: valueColor ?? (isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThemeOption({
    required String label,
    required IconData icon,
    required ThemeMode mode,
    required ThemeMode currentMode,
  }) {
    final isSelected = mode == currentMode;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          ref.read(themeModeProvider.notifier).setThemeMode(mode);
          ref.read(settingsProvider.notifier).setThemeMode(mode.name);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            gradient: isSelected ? AppColors.accentGradient : null,
            color: isSelected
                ? null
                : (isDark ? Colors.white : Colors.black).withValues(alpha: isDark ? 0.06 : 0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? Colors.transparent : Colors.white.withValues(alpha: 0.15),
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                color: isSelected
                    ? Colors.white
                    : (isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary),
                size: 20,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: AppTextStyles.caption.copyWith(
                  color: isSelected
                      ? Colors.white
                      : (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary),
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQualityRadio({
    required String title,
    required String subtitle,
    required PhotoQuality quality,
    required PhotoQuality current,
    required bool isDark,
  }) {
    final isSelected = quality == current;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        ref.read(settingsProvider.notifier).setPhotoQuality(quality);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(
              isSelected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
              color: isSelected
                  ? (isDark ? AppColors.darkAccent : AppColors.lightAccent)
                  : (isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary),
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.body.copyWith(
                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AppTextStyles.caption.copyWith(
                      color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
