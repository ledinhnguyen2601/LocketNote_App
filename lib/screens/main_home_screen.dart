import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/ledger_queries.dart';
import '../data/settings_store.dart';
import '../services/auth_service.dart';
import '../services/connectivity_service.dart';
import '../services/notification_service.dart';
import '../services/sync_engine.dart';
import '../widgets/app_toast.dart';
import '../widgets/floating_glass_tab_bar.dart';
import '../widgets/gradient_background.dart';
import 'expense_list_screen.dart';
import 'ledgers_screen.dart';
import 'summary_screen.dart';
import 'sync_sheet.dart';
import 'today_screen.dart';

class MainHomeScreen extends ConsumerStatefulWidget {
  const MainHomeScreen({super.key});

  @override
  ConsumerState<MainHomeScreen> createState() => _MainHomeScreenState();
}

class _MainHomeScreenState extends ConsumerState<MainHomeScreen> with WidgetsBindingObserver {
  int _currentIndex = 0;
  ProviderSubscription<AsyncValue<bool>>? _onlineSubscription;
  ProviderSubscription<String>? _activeLedgerSubscription;
  StreamSubscription<String?>? _notificationSubscription;
  SyncEngine? _syncEngine;
  DateTime? _lastBackPressTime;

  final List<Widget> _screens = const [
    TodayScreen(),
    ExpenseListScreen(),
    SummaryScreen(),
    LedgersScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncEngine = ref.read(syncEngineProvider);

    // Sync initial tab from homeTabIndexProvider if already set
    final initialTab = ref.read(homeTabIndexProvider);
    if (initialTab != _currentIndex) {
      _currentIndex = initialTab;
    }

    // App start sync trigger (Task T3)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _triggerAutoSync();
      _scheduleNotifications();

      final initialActiveId = ref.read(activeLedgerIdProvider);
      if (initialActiveId.isNotEmpty && !initialActiveId.startsWith('personal_')) {
        _syncEngine?.startForegroundListener(initialActiveId);
      }
    });

    // Listen to active ledger ID changes to update realtime snapshot listener (G7)
    _activeLedgerSubscription = ref.listenManual<String>(activeLedgerIdProvider, (previous, next) {
      if (next.isNotEmpty && !next.startsWith('personal_')) {
        _syncEngine?.startForegroundListener(next);
      } else {
        _syncEngine?.stopForegroundListener();
      }
    });

    // Handle tapping on notifications (Task B3, G12.2)
    _notificationSubscription = NotificationService.instance.selectNotificationStream.stream.listen((payload) {
      if (payload == null) return;
      if (!mounted) return;
      if (payload == 'route:/summary') {
        ref.read(homeTabIndexProvider.notifier).setIndex(2);
        setState(() => _currentIndex = 2);
      } else if (payload == 'route:/settings') {
        // G12.2: Avatar & Notification routes push SettingsScreen
        context.push('/settings');
      } else if (payload == 'route:/sync') {
        // G12.2: Pushes settings and opens sync sheet
        context.push('/settings');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) SyncSheet.show(context);
        });
      } else if (payload == 'route:/ledgers' || payload == 'route:/groups') {
        ref.read(homeTabIndexProvider.notifier).setIndex(3);
        setState(() => _currentIndex = 3);
      } else if (payload == 'route:/' || payload == 'route:/today') {
        ref.read(homeTabIndexProvider.notifier).setIndex(0);
        setState(() => _currentIndex = 0);
      } else if (payload.startsWith('route:')) {
        context.push(payload.substring(6));
      }
    });

    // Network change sync trigger (Task T3)
    _onlineSubscription = ref.listenManual<AsyncValue<bool>>(
      isOnlineProvider,
      (previous, next) {
        if (next.value == true && previous?.value != true) {
          _triggerAutoSync();
        }
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // App resume sync trigger (Task T3, R2) & re-schedule notifications (Task B3, R4)
    if (state == AppLifecycleState.resumed) {
      _triggerAutoSyncIfStale();
      _scheduleNotifications();
      final activeId = ref.read(activeLedgerIdProvider);
      if (activeId.isNotEmpty && !activeId.startsWith('personal_')) {
        ref.read(syncEngineProvider).startForegroundListener(activeId);
      }
    } else if (state == AppLifecycleState.paused) {
      ref.read(syncEngineProvider).stopForegroundListener();
    }
  }

  Future<void> _scheduleNotifications() async {
    final settings = ref.read(settingsProvider);
    if (!settings.notificationsEnabled) {
      await NotificationService.instance.cancelDailyReminder();
      return;
    }

    if (settings.dailyReminderEnabled) {
      try {
        final repo = ref.read(expenseRepositoryProvider);
        final todayExp = await repo.getExpensesForToday();
        await NotificationService.instance.scheduleDailyReminder(
          hour: settings.dailyReminderHour,
          minute: settings.dailyReminderMinute,
          hasExpenseToday: todayExp.isNotEmpty,
        );
      } catch (e) {
        debugPrint('[NOTIFICATION] scheduleDailyReminder error: $e');
      }
    } else {
      await NotificationService.instance.cancelDailyReminder();
    }

    if (settings.monthEndReminderEnabled) {
      try {
        await NotificationService.instance.scheduleMonthEndReminder();
      } catch (e) {
        debugPrint('[NOTIFICATION] scheduleMonthEndReminder error: $e');
      }
    }
  }

  void _triggerAutoSyncIfStale() {
    final settings = ref.read(settingsProvider);
    final lastSyncAt = settings.lastSyncAt;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    if (lastSyncAt == null || (nowMs - lastSyncAt) > 60000) {
      _triggerAutoSync();
    }
  }

  void _triggerAutoSync() {
    final user = ref.read(authStateProvider).value;
    final settings = ref.read(settingsProvider);
    if (user != null) {
      ref.read(syncEngineProvider).syncNow(
            user: user,
            settings: settings,
            isManual: false,
            onSyncSuccess: (timestamp) {
              ref.read(settingsProvider.notifier).setLastSyncAt(timestamp);
            },
          );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _syncEngine?.stopForegroundListener();
    _activeLedgerSubscription?.close();
    _onlineSubscription?.close();
    _notificationSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(homeTabIndexProvider, (prev, next) {
      if (next != _currentIndex && mounted) {
        setState(() => _currentIndex = next);
      }
    });
    final totalOwnerPendingCount = ref.watch(totalOwnerPendingDeleteRequestsProvider).value ?? 0;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        // If not on "Hôm nay" (tab 0), switch to "Hôm nay" tab
        if (_currentIndex != 0) {
          setState(() => _currentIndex = 0);
          return;
        }

        // On "Hôm nay" tab: double back press within 2 seconds exits app
        final now = DateTime.now();
        if (_lastBackPressTime == null ||
            now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
          _lastBackPressTime = now;
          AppToast.showInfo(context, 'Nhấn back lần nữa để thoát');
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        extendBody: true,
        body: GradientBackground(
          child: Stack(
            children: [
              // IndexedStack preserves tab states
              IndexedStack(
                index: _currentIndex,
                children: _screens,
              ),

              // Floating Glass Tab Bar at the bottom
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Center(
                  child: FloatingGlassTabBar(
                    currentIndex: _currentIndex,
                    pendingDeleteRequestsCount: totalOwnerPendingCount,
                    onTabSelected: (index) {
                      ref.read(homeTabIndexProvider.notifier).setIndex(index);
                      setState(() => _currentIndex = index);
                      _triggerAutoSyncIfStale();
                    },
                    onCameraTap: () => context.push('/camera'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
