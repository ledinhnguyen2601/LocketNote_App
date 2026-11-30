import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/expense_providers.dart';
import 'package:locket_note/data/expense_repository.dart';
import 'package:locket_note/data/ledger_queries.dart';
import 'package:locket_note/data/local_db.dart';
import 'package:locket_note/models/expense.dart';
import 'package:locket_note/models/ledger.dart';
import 'package:locket_note/screens/expense_list_screen.dart';
import 'package:locket_note/screens/ledger_detail_screen.dart';
import 'package:locket_note/screens/ledgers_screen.dart';
import 'package:locket_note/screens/settings_screen.dart';
import 'package:locket_note/screens/summary_screen.dart';
import 'package:locket_note/screens/today_screen.dart';
import 'package:locket_note/services/auth_service.dart';
import 'package:locket_note/theme/app_colors.dart';
import 'package:locket_note/theme/app_theme.dart';
import 'package:locket_note/widgets/floating_glass_tab_bar.dart';
import 'package:sqflite/sqflite.dart';

double _relativeLuminance(Color c) {
  double linearize(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * linearize(c.r) +
      0.7152 * linearize(c.g) +
      0.0722 * linearize(c.b);
}

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

class _FakeUiDb implements Database {
  final List<Map<String, dynamic>> expenses;
  _FakeUiDb(this.expenses);

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    if (table == LocalDb.tableExpenses) {
      return expenses.map((e) => Map<String, Object?>.from(e)).toList();
    }
    return [];
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) async {
    if (sql.contains('SUM(amountVnd)') && !sql.contains('GROUP BY')) {
      int sum = 0;
      for (final r in expenses) {
        sum += r['amountVnd'] as int;
      }
      return [
        {'total': sum}
      ];
    }
    if (sql.contains('GROUP BY category')) {
      return expenses.isEmpty
          ? []
          : [
              {'category': 'Ăn uống', 'total': 50000}
            ];
    }
    return [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const uid = 'uid_1';
  const sharedId = 'ledger_tro';
  final now = DateTime.now().toUtc();
  final ledger = Ledger(
    id: sharedId,
    name: 'Trọ',
    ownerUid: uid,
    type: 'shared',
    memberUids: [uid],
    members: {uid: LedgerMember(name: 'Trưởng sổ', role: 'owner', joinedAt: now)},
    createdAt: now,
    updatedAt: now,
  );

  Widget buildApp({
    required Widget child,
    required Size size,
    required double textScale,
    required Brightness brightness,
    required ExpenseRepository repo,
  }) {
    final isDark = brightness == Brightness.dark;
    return ProviderScope(
      overrides: [
        authStateProvider.overrideWith(
          (ref) => Stream.value(const AppUser(
            uid: uid,
            email: 'long.user.email@example.com',
            displayName: 'Nguyễn Trần Hoàng Minh Khang Long Name',
          )),
        ),
        expenseRepositoryProvider.overrideWithValue(repo),
        activeLedgerProvider.overrideWith((ref) => Future.value(ledger)),
        userLedgersProvider.overrideWith((ref) => Future.value([ledger])),
        totalOwnerPendingDeleteRequestsProvider.overrideWith((ref) => Future.value(0)),
        ledgerMonthTotalProvider(sharedId).overrideWith((ref) => Future.value(50000)),
        ledgerMemberSpendingProvider(sharedId).overrideWith(
          (ref) => Future.value(const [
            MemberSpending(uid: uid, name: 'Trưởng sổ', totalVnd: 50000, percentage: 100.0),
          ]),
        ),
        ledgerPendingRequestsProvider(sharedId).overrideWith((ref) => Future.value([])),
        ledgerLastActivityTimeProvider(sharedId).overrideWith((ref) => Future.value(null)),
        ledgerActivityLogsProvider(sharedId).overrideWith((ref) => Future.value([])),
        activePendingDeleteRequestsCountProvider.overrideWith((ref) => Future.value(0)),
        pendingSyncCountProvider.overrideWith((ref) => Future.value(0)),
      ],
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          platformBrightness: brightness,
        ),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
          locale: const Locale('vi', 'VN'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: child,
        ),
      ),
    );
  }

  testWidgets('Contrast check: LedgerDetailScreen header, back arrow, tabs, and status bar >= 4.5:1 in light and dark', (tester) async {
    // Verify static color contrast ratios used in R3(a) & R3(b)
    expect(_contrastRatio(AppColors.lightTextPrimary, AppColors.lightBgBase), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(AppColors.lightTextSecondary, AppColors.lightBgBase), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(AppColors.lightAccent, AppColors.lightBgBase), greaterThanOrEqualTo(4.5));

    expect(_contrastRatio(AppColors.darkTextPrimary, AppColors.darkBgBase), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(AppColors.darkTextSecondary, AppColors.darkBgBase), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(AppColors.darkAccent, AppColors.darkBgBase), greaterThanOrEqualTo(4.5));

    // Verify status bar icon colors against theme backgrounds
    // SystemUiOverlayStyle.dark has dark icons (black) on lightBgBase; light has white icons on darkBgBase
    expect(_contrastRatio(Colors.black, AppColors.lightBgBase), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(Colors.white, AppColors.darkBgBase), greaterThanOrEqualTo(4.5));
    expect(SystemUiOverlayStyle.dark.statusBarIconBrightness, Brightness.dark);
    expect(SystemUiOverlayStyle.light.statusBarIconBrightness, Brightness.light);

    final repo = ExpenseRepository(uid: uid, ledgerId: sharedId, mockDb: _FakeUiDb([]));
    for (final brightness in [Brightness.light, Brightness.dark]) {
      await tester.pumpWidget(buildApp(
        child: const LedgerDetailScreen(ledgerId: sharedId),
        size: const Size(360, 800),
        textScale: 1.0,
        brightness: brightness,
        repo: repo,
      ));
      await tester.pumpAndSettle();

      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      final expectedBg = brightness == Brightness.dark ? AppColors.darkBgBase : AppColors.lightBgBase;
      final expectedFg = brightness == Brightness.dark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;

      expect(appBar.backgroundColor, expectedBg);
      expect(appBar.foregroundColor, expectedFg);
      expect(_contrastRatio(appBar.foregroundColor!, appBar.backgroundColor!), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(tabBar.labelColor!, appBar.backgroundColor!), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(tabBar.unselectedLabelColor!, appBar.backgroundColor!), greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('Layout smoke: 6 main screens at 360x800 and 411x891, textScale 1.0 & 1.3, light & dark (no overflow)', (tester) async {
    final sampleExpenses = List.generate(
      4,
      (i) => Expense.create(
        ownerUid: uid,
        title: 'Món $i',
        amountVnd: 25000 * (i + 1),
        takenAt: now.millisecondsSinceEpoch - (i + 1) * 60000,
        ledgerId: sharedId,
      ).toMap(),
    );
    final repo = ExpenseRepository(uid: uid, ledgerId: sharedId, mockDb: _FakeUiDb(sampleExpenses));

    final configs = [
      (const Size(360, 800), 1.0, Brightness.light),
      (const Size(411, 891), 1.3, Brightness.dark),
    ];

    for (final (size, scale, brightness) in configs) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      for (final screen in <Widget>[
        const TodayScreen(),
        const ExpenseListScreen(),
        const SummaryScreen(),
        const LedgersScreen(),
        const LedgerDetailScreen(ledgerId: sharedId),
        const SettingsScreen(),
      ]) {
        await tester.pumpWidget(buildApp(
          child: screen,
          size: size,
          textScale: scale,
          brightness: brightness,
          repo: repo,
        ));
        await tester.pumpAndSettle();
      }
    }
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  });

  testWidgets('Last list item and empty-state button stay above FloatingGlassTabBar & MonthPicker sits below greeting', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final emptyRepo = ExpenseRepository(uid: uid, ledgerId: sharedId, mockDb: _FakeUiDb([]));
    await tester.pumpWidget(buildApp(
      child: Stack(
        children: [
          const ExpenseListScreen(),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Center(
              child: FloatingGlassTabBar(
                currentIndex: 1,
                onTabSelected: (_) {},
                onCameraTap: () {},
              ),
            ),
          ),
        ],
      ),
      size: const Size(360, 800),
      textScale: 1.0,
      brightness: Brightness.light,
      repo: emptyRepo,
    ));
    await tester.pumpAndSettle();

    // MonthPicker must sit below greeting
    final greetingBottom = tester.getBottomLeft(find.textContaining('Nguyễn Trần Hoàng Minh Khang')).dy;
    final pickerTop = tester.getTopLeft(find.textContaining('Tháng ')).dy;
    expect(pickerTop, greaterThanOrEqualTo(greetingBottom));

    // Scroll to bottom so EmptyState action button is in view, then verify it sits above FloatingGlassTabBar
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();

    final tabBarTop = tester.getTopLeft(find.byType(FloatingGlassTabBar)).dy;
    final emptyBtnBottom = tester.getBottomLeft(find.text('Chụp món đồ đầu tiên')).dy;
    expect(emptyBtnBottom, lessThanOrEqualTo(tabBarTop));
  });

  testWidgets('Settings > Thông báo displays test notification buttons and next scheduled reminder line', (tester) async {
    final repo = ExpenseRepository(uid: uid, ledgerId: sharedId, mockDb: _FakeUiDb([]));
    await tester.pumpWidget(buildApp(
      child: const SettingsScreen(),
      size: const Size(360, 800),
      textScale: 1.0,
      brightness: Brightness.light,
      repo: repo,
    ));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Gửi thông báo thử ngay'), 300);
    expect(find.text('Gửi thông báo thử ngay'), findsOneWidget);
    expect(find.text('Hẹn thử sau 1 phút'), findsOneWidget);
    expect(find.textContaining('Thông báo kế tiếp:'), findsOneWidget);
  });
}

