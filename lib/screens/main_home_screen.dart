import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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

class _MainHomeScreenState extends ConsumerState<MainHomeScreen> {
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    TodayScreen(),
    ExpenseListScreen(),
    SummaryScreen(),
    SettingsScreen(),
  ];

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
