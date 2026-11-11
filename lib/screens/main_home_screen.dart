import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/settings_store.dart';
import '../services/auth_service.dart';
import '../services/connectivity_service.dart';
import '../services/sync_engine.dart';
import '../widgets/floating_glass_tab_bar.dart';
import '../widgets/gradient_background.dart';
import 'expense_list_screen.dart';
import 'settings_screen.dart';
import 'summary_screen.dart';
import 'today_screen.dart';

class MainHomeScreen extends ConsumerStatefulWidget {
  const MainHomeScreen({super.key});

  @override
  ConsumerState<MainHomeScreen> createState() => _MainHomeScreenState();
}

class _MainHomeScreenState extends ConsumerState<MainHomeScreen> with WidgetsBindingObserver {
  int _currentIndex = 0;
  ProviderSubscription<AsyncValue<bool>>? _onlineSubscription;

  final List<Widget> _screens = const [
    TodayScreen(),
    ExpenseListScreen(),
    SummaryScreen(),
    SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // App start sync trigger (Task T3)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _triggerAutoSync();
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
    // App resume sync trigger (Task T3)
    if (state == AppLifecycleState.resumed) {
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
    _onlineSubscription?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                  onTabSelected: (index) {
                    setState(() => _currentIndex = index);
                  },
                  onCameraTap: () => context.push('/camera'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
