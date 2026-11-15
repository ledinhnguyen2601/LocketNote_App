import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/meter.dart';
import '../screens/add_expense_screen.dart';
import '../screens/camera_screen.dart';
import '../screens/create_meter_screen.dart';
import '../screens/expense_detail_screen.dart';
import '../screens/join_ledger_screen.dart';
import '../screens/ledger_activity_log_screen.dart';
import '../screens/ledger_detail_screen.dart';
import '../screens/ledger_invite_screen.dart';
import '../screens/ledger_members_screen.dart';
import '../screens/ledgers_screen.dart';
import '../screens/login_screen.dart';
import '../screens/main_home_screen.dart';
import '../screens/meter_detail_screen.dart';
import '../screens/meter_reading_result_screen.dart';
import '../screens/meter_scan_screen.dart';
import '../screens/meters_screen.dart';
import '../screens/parcel_add_screen.dart';
import '../screens/parcel_screen.dart';
import '../screens/parcel_verify_screen.dart';
import '../screens/permissions_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/widget_gallery_screen.dart';
import '../services/auth_service.dart';

// Key for root navigator
final rootNavigatorKey = GlobalKey<NavigatorState>();

CustomTransitionPage<T> buildPageWithTransition<T>({
  required BuildContext context,
  required GoRouterState state,
  required Widget child,
}) {
  return CustomTransitionPage<T>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 300),
    reverseTransitionDuration: const Duration(milliseconds: 300),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOut);
      return FadeTransition(
        opacity: curved,
        child: child,
      );
    },
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  final authService = ref.watch(authServiceProvider);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: _AuthListenable(authService),
    redirect: (context, state) {
      final isLoggedIn = authService.currentUser != null;
      final isLoggingIn = state.matchedLocation == '/login';

      if (!isLoggedIn && !isLoggingIn) {
        return '/login';
      }
      if (isLoggedIn && isLoggingIn) {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) => buildPageWithTransition(
          context: context,
          state: state,
          child: const LoginScreen(),
        ),
      ),
      GoRoute(
        path: '/permissions',
        pageBuilder: (context, state) => buildPageWithTransition(
          context: context,
          state: state,
          child: const PermissionsScreen(),
        ),
      ),
      GoRoute(
        path: '/camera',
        pageBuilder: (context, state) => buildPageWithTransition(
          context: context,
          state: state,
          child: const CameraScreen(),
        ),
      ),
      GoRoute(
        path: '/add-expense',
        pageBuilder: (context, state) {
          final extra = state.extra as Map<String, dynamic>? ?? {};
          return buildPageWithTransition(
            context: context,
            state: state,
            child: AddExpenseScreen(
              rawImagePath: (extra['rawImagePath'] as String?) ?? '',
              takenAtUtcMs: (extra['takenAt'] as int?) ?? DateTime.now().toUtc().millisecondsSinceEpoch,
              lat: extra['lat'] as double?,
              lng: extra['lng'] as double?,
              address: extra['address'] as String?,
            ),
          );
        },
      ),
      GoRoute(
        path: '/expense/:id',
        pageBuilder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          return buildPageWithTransition(
            context: context,
            state: state,
            child: ExpenseDetailScreen(expenseId: id),
          );
        },
      ),
      GoRoute(
        path: '/ledgers',
        pageBuilder: (context, state) => buildPageWithTransition(
          context: context,
          state: state,
          child: const LedgersScreen(),
        ),
      ),
      GoRoute(
        path: '/ledgers/join',
        pageBuilder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          final code =
              extra?['code'] as String? ?? state.uri.queryParameters['code'];
          return buildPageWithTransition(
            context: context,
            state: state,
            child: JoinLedgerScreen(initialCode: code),
          );
        },
      ),
      GoRoute(
        path: '/ledgers/:ledgerId/invite',
        pageBuilder: (context, state) {
          final ledgerId = state.pathParameters['ledgerId'] ?? '';
          return buildPageWithTransition(
            context: context,
            state: state,
            child: LedgerInviteScreen(ledgerId: ledgerId),
          );
        },
      ),
      GoRoute(
        path: '/ledgers/:ledgerId/members',
        pageBuilder: (context, state) {
          final ledgerId = state.pathParameters['ledgerId'] ?? '';
          return buildPageWithTransition(
            context: context,
            state: state,
            child: LedgerMembersScreen(ledgerId: ledgerId),
          );
        },
      ),
      GoRoute(
        path: '/ledgers/:ledgerId/logs',
        pageBuilder: (context, state) {
          final ledgerId = state.pathParameters['ledgerId'] ?? '';
          return buildPageWithTransition(
            context: context,
            state: state,
            child: LedgerActivityLogScreen(ledgerId: ledgerId),
          );
        },
      ),
      GoRoute(
        path: '/ledgers/:ledgerId',
        pageBuilder: (context, state) {
          final ledgerId = state.pathParameters['ledgerId'] ?? '';
          final tabIndexStr = state.uri.queryParameters['tab'];
          final initialTab = tabIndexStr != null ? int.tryParse(tabIndexStr) ?? 0 : 0;
          return buildPageWithTransition(
            context: context,
            state: state,
            child: LedgerDetailScreen(ledgerId: ledgerId, initialTabIndex: initialTab),
          );
        },
      ),
      GoRoute(
        path: '/settings',
        pageBuilder: (context, state) => buildPageWithTransition(
          context: context,
          state: state,
          child: const SettingsScreen(),
        ),
      ),
      GoRoute(
        path: '/meters',
        pageBuilder: (context, state) => buildPageWithTransition(
          context: context,
          state: state,
          child: const MetersScreen(),
        ),
      ),
      GoRoute(
        path: '/meters/create',
        pageBuilder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          final meter = extra?['meter'] as Meter?;
          return buildPageWithTransition(
            context: context,
            state: state,
            child: CreateMeterScreen(meter: meter),
          );
        },
      ),
      GoRoute(
        path: '/meters/:meterId',
        pageBuilder: (context, state) {
          final meterId = state.pathParameters['meterId'] ?? '';
          return buildPageWithTransition(
            context: context,
            state: state,
            child: MeterDetailScreen(meterId: meterId),
          );
        },
      ),
      GoRoute(
        path: '/meters/:meterId/scan',
        pageBuilder: (context, state) {
          final meterId = state.pathParameters['meterId'] ?? '';
          return buildPageWithTransition(
            context: context,
            state: state,
            child: MeterScanScreen(meterId: meterId),
          );
        },
      ),
      GoRoute(
        path: '/meters/:meterId/readings/:readingId',
        pageBuilder: (context, state) {
          final meterId = state.pathParameters['meterId'] ?? '';
          final readingId = state.pathParameters['readingId'] ?? '';
          return buildPageWithTransition(
            context: context,
            state: state,
            child: MeterReadingResultScreen(meterId: meterId, readingId: readingId),
          );
        },
      ),
      GoRoute(
        path: '/parcel',
        pageBuilder: (context, state) => buildPageWithTransition(
          context: context,
          state: state,
          child: const ParcelScreen(),
        ),
      ),
      GoRoute(
        path: '/parcel/add',
        pageBuilder: (context, state) => buildPageWithTransition(
          context: context,
          state: state,
          child: const ParcelAddScreen(),
        ),
      ),
      GoRoute(
        path: '/parcel/verify',
        pageBuilder: (context, state) => buildPageWithTransition(
          context: context,
          state: state,
          child: const ParcelVerifyScreen(),
        ),
      ),
      GoRoute(
        path: '/',
        pageBuilder: (context, state) => buildPageWithTransition(
          context: context,
          state: state,
          child: const MainHomeScreen(),
        ),
      ),
      if (kDebugMode)
        GoRoute(
          path: '/gallery',
          pageBuilder: (context, state) => buildPageWithTransition(
            context: context,
            state: state,
            child: const WidgetGalleryScreen(),
          ),
        ),
    ],
  );
});

class _AuthListenable extends ChangeNotifier {
  final AuthService _authService;
  late final StreamSubscription<AppUser?> _subscription;

  _AuthListenable(this._authService) {
    _subscription = _authService.authStateChanges.listen((_) {
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

