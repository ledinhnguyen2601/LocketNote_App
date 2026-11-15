import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:locket_note/data/expense_providers.dart';
import 'package:locket_note/data/ledger_queries.dart';
import 'package:locket_note/models/ledger.dart';
import 'package:locket_note/screens/main_home_screen.dart';
import 'package:locket_note/screens/settings_screen.dart';
import 'package:locket_note/services/auth_service.dart';
import 'package:locket_note/services/notification_service.dart';
import 'package:locket_note/widgets/app_avatar_button.dart';
import 'package:locket_note/widgets/floating_glass_tab_bar.dart';
import 'package:locket_note/widgets/ledger_picker_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget buildTestableWidget(Widget child, {List<dynamic> overrides = const []}) {
    return ProviderScope(
      overrides: overrides.cast(),
      child: MaterialApp(
        locale: const Locale('vi', 'VN'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [
          Locale('vi', 'VN'),
          Locale('en', 'US'),
        ],
        home: child,
      ),
    );
  }

  group('G12.1 Bottom Tab Bar Tests', () {
    testWidgets('shows 5 tabs including Nhóm and NO Cá nhân', (tester) async {
      int selectedTab = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: FloatingGlassTabBar(
              currentIndex: selectedTab,
              onTabSelected: (idx) => selectedTab = idx,
              onCameraTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify the 4 text tabs on FloatingGlassTabBar: Hôm nay, Danh sách, Tổng kết, Nhóm
      expect(find.text('Hôm nay'), findsOneWidget);
      expect(find.text('Danh sách'), findsOneWidget);
      expect(find.text('Tổng kết'), findsOneWidget);
      expect(find.text('Nhóm'), findsOneWidget);
      expect(find.byIcon(Icons.group_rounded), findsOneWidget);

      // Verify "Cá nhân" is NO LONGER a tab
      expect(find.text('Cá nhân'), findsNothing);
      expect(find.byIcon(Icons.person_outline_rounded), findsNothing);
    });

    testWidgets('shows red badge with correct pending delete requests count', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: FloatingGlassTabBar(
              currentIndex: 3,
              pendingDeleteRequestsCount: 5,
              onTabSelected: (_) {},
              onCameraTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Red badge shows "5" on Nhóm tab
      expect(find.text('5'), findsOneWidget);
    });

    testWidgets('hides badge when count is 0', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: FloatingGlassTabBar(
              currentIndex: 3,
              pendingDeleteRequestsCount: 0,
              onTabSelected: (_) {},
              onCameraTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0'), findsNothing);
    });
  });

  group('G12.2 Avatar Button Tests', () {
    testWidgets('Avatar button is minimum 44x44 and opens Settings with back arrow', (tester) async {
      const testUser = AppUser(
        uid: 'user_123',
        email: 'test@example.com',
        displayName: 'Nguyên Lê',
        photoUrl: null,
      );

      final router = GoRouter(
        initialLocation: '/test',
        routes: [
          GoRoute(
            path: '/test',
            builder: (context, state) => const Scaffold(
              body: SafeArea(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [AppAvatarButton()],
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateProvider.overrideWith((ref) => Stream.value(testUser)),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('vi', 'VN'),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final avatarFinder = find.byType(AppAvatarButton);
      expect(avatarFinder, findsOneWidget);

      // Verify touch target is at least 44x44 (G12.2)
      final avatarSize = tester.getSize(avatarFinder);
      expect(avatarSize.width, greaterThanOrEqualTo(44.0));
      expect(avatarSize.height, greaterThanOrEqualTo(44.0));

      // Shows initial 'N'
      expect(find.text('N'), findsOneWidget);

      // Tap avatar -> opens SettingsScreen
      await tester.tap(avatarFinder);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Cá nhân & Cài đặt'), findsOneWidget);

      // Verify visible back arrow button with min 48x48 touch target
      final backButtonFinder = find.byTooltip('Quay lại');
      expect(backButtonFinder, findsOneWidget);
      final backSize = tester.getSize(backButtonFinder);
      expect(backSize.width, greaterThanOrEqualTo(48.0));
      expect(backSize.height, greaterThanOrEqualTo(48.0));

      // Tap back -> returns to previous screen
      await tester.tap(backButtonFinder);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.byType(AppAvatarButton), findsOneWidget);
    });
  });

  group('G12.3 Quick Switcher Tests', () {
    testWidgets('sheet only lists ledgers, has no create/join buttons, and has "Quản lý nhóm"', (tester) async {
      const testUid = 'user_123';
      final personalLedger = Ledger.personal(uid: testUid, displayName: 'Nguyên');
      final sharedLedger = Ledger(
        id: 'shared_456',
        name: 'Trọ KTX Bách Khoa',
        ownerUid: testUid,
        type: 'shared',
        memberUids: [testUid, 'user_2'],
        members: {
          testUid: LedgerMember(name: 'Nguyên', role: 'owner', joinedAt: DateTime.now().toUtc()),
          'user_2': LedgerMember(name: 'Nam', role: 'member', joinedAt: DateTime.now().toUtc()),
        },
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );

      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((ref) => Stream.value(const AppUser(uid: testUid, email: 'test@a.com'))),
          activeLedgerIdProvider.overrideWith(() => _MockActiveLedgerIdNotifier(personalLedger.id)),
          userLedgersProvider.overrideWith((ref) => Future.value([personalLedger, sharedLedger])),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            locale: Locale('vi', 'VN'),
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: LedgerPickerSheet(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Lists ledgers
      expect(find.text('Sổ cá nhân'), findsOneWidget);
      expect(find.text('Trọ KTX Bách Khoa'), findsOneWidget);
      expect(find.text('2/5 thành viên'), findsOneWidget);

      // 2. Personal ledger has NO role label (G12.3)
      // "Trưởng sổ" appears once for sharedLedger only
      expect(find.text('Trưởng sổ'), findsOneWidget);

      // 3. Must NOT contain "Tạo sổ mới" or "Nhập mã mời" (G12.3)
      expect(find.text('Tạo sổ mới'), findsNothing);
      expect(find.text('Nhập mã mời'), findsNothing);

      // 4. Has link "Quản lý nhóm"
      final manageGroupFinder = find.text('Quản lý nhóm');
      expect(manageGroupFinder, findsOneWidget);

      // 5. Tapping "Quản lý nhóm" sets homeTabIndexProvider to 3 (Nhóm tab)
      await tester.tap(manageGroupFinder);
      await tester.pumpAndSettle();

      expect(container.read(homeTabIndexProvider), equals(3));
    });
  });

  group('G12.4 Nhóm Tab & Main Navigation Tests', () {
    testWidgets('MainHomeScreen back from other tabs switches to Hôm nay', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        buildTestableWidget(const MainHomeScreen()),
      );
      await tester.pumpAndSettle();

      // Initially on Hôm nay (tab 0)
      expect(find.text('Tổng chi hôm nay'), findsOneWidget);

      // Switch to Nhóm tab (tab 3)
      await tester.tap(find.text('Nhóm'));
      await tester.pumpAndSettle();

      // On Nhóm tab: title "Nhóm & sổ chi tiêu" exists (G12.4)
      expect(find.text('Nhóm & sổ chi tiêu'), findsOneWidget);

      // Both prominent buttons exist on Nhóm tab (G12.4)
      expect(find.text('Tạo sổ mới'), findsOneWidget);
      expect(find.text('Nhập mã mời'), findsWidgets);

      // PopScope trigger: system back from Nhóm returns to Hôm nay (G12.7)
      final dynamic widgetsAppState = tester.state(find.byType(WidgetsApp));
      await widgetsAppState.didPopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Tổng chi hôm nay'), findsOneWidget);
    });

    testWidgets('notification payloads route correctly (G12.2)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(path: '/', builder: (context, state) => const MainHomeScreen()),
          GoRoute(path: '/settings', builder: (context, state) => const SettingsScreen()),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('vi', 'VN'),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Simulate tapping route:/settings notification payload
      NotificationService.instance.selectNotificationStream.add('route:/settings');
      await tester.pumpAndSettle();

      // Opens Settings screen
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Cá nhân & Cài đặt'), findsOneWidget);
    });
  });
}

class _MockActiveLedgerIdNotifier extends ActiveLedgerIdNotifier {
  final String _initialId;
  _MockActiveLedgerIdNotifier(this._initialId);

  @override
  String build() => _initialId;
}
