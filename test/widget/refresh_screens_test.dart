import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/expense_providers.dart';
import 'package:locket_note/data/expense_repository.dart';
import 'package:locket_note/data/ledger_queries.dart';
import 'package:locket_note/data/local_db.dart';
import 'package:locket_note/models/app_settings.dart';
import 'package:locket_note/models/expense.dart';
import 'package:locket_note/models/ledger.dart';
import 'package:locket_note/screens/expense_list_screen.dart';
import 'package:locket_note/screens/ledger_detail_screen.dart';
import 'package:locket_note/screens/ledgers_screen.dart';
import 'package:locket_note/screens/summary_screen.dart';
import 'package:locket_note/screens/today_screen.dart';
import 'package:locket_note/services/auth_service.dart';
import 'package:locket_note/services/ledger_service.dart';
import 'package:locket_note/services/sync_engine.dart';
import 'package:locket_note/theme/app_theme.dart';
import 'package:sqflite/sqflite.dart';

class _InMemoryRefreshDb implements Database {
  final Map<String, Map<String, dynamic>> expenses = {};
  final Map<String, Map<String, dynamic>> ledgers = {};

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    final id = values['id'] as String;
    if (table == LocalDb.tableExpenses) {
      expenses[id] = Map<String, dynamic>.from(values);
    } else if (table == LocalDb.tableLedgers) {
      ledgers[id] = Map<String, dynamic>.from(values);
    }
    return 1;
  }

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
    if (table == LocalDb.tableLedgers) {
      return ledgers.values.map((r) => Map<String, Object?>.from(r)).toList();
    }
    if (table == LocalDb.tableExpenses) {
      Iterable<Map<String, dynamic>> rows =
          expenses.values.where((r) => r['deleted'] == 0 || r['deleted'] == false);
      if (where != null && whereArgs != null && whereArgs.length >= 2) {
        final start = whereArgs[0] as int;
        final end = whereArgs[1] as int;
        rows = rows.where((r) =>
            (r['takenAt'] as int) >= start && (r['takenAt'] as int) <= end);
        if (where.contains('AND ledgerId = ?')) {
          final lid = whereArgs[2] as String;
          rows = rows.where((r) => r['ledgerId'] == lid);
        }
      }
      return rows.map((r) => Map<String, Object?>.from(r)).toList();
    }
    return [];
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) async {
    final rows = expenses.values.where((r) => r['deleted'] == 0 || r['deleted'] == false);
    if (sql.contains('SUM(amountVnd)') && !sql.contains('GROUP BY')) {
      int sum = 0;
      for (final r in rows) {
        if (arguments != null && arguments.length >= 2) {
          final start = arguments[0] as int;
          final end = arguments[1] as int;
          final taken = r['takenAt'] as int;
          if (taken >= start && taken <= end) sum += r['amountVnd'] as int;
        } else {
          sum += r['amountVnd'] as int;
        }
      }
      return [
        {'total': sum}
      ];
    }
    if (sql.contains('GROUP BY category')) {
      final map = <String, int>{};
      for (final r in rows) {
        final cat = r['category'] as String;
        map[cat] = (map[cat] ?? 0) + (r['amountVnd'] as int);
      }
      return map.entries.map((e) => {'category': e.key, 'total': e.value}).toList();
    }
    if (sql.contains('GROUP BY createdBy')) {
      final map = <String, Map<String, dynamic>>{};
      for (final r in rows) {
        final by = (r['createdBy'] as String?) ?? '';
        final name = (r['createdByName'] as String?) ?? '';
        map.putIfAbsent(by, () => {'createdBy': by, 'createdByName': name, 'total': 0});
        map[by]!['total'] = (map[by]!['total'] as int) + (r['amountVnd'] as int);
      }
      return map.values.map((m) => Map<String, Object?>.from(m)).toList();
    }
    return [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TrackingSyncEngine extends SyncEngine {
  int syncNowCalls = 0;
  int forcePullCalls = 0;

  _TrackingSyncEngine({required super.repo});

  @override
  Future<void> syncNow({
    required AppUser? user,
    required AppSettings settings,
    bool isManual = false,
    void Function(int timestamp)? onSyncSuccess,
  }) async {
    syncNowCalls++;
  }

  @override
  Future<int> forcePullLedger(String ledgerId, String uid) async {
    forcePullCalls++;
    return 1;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const uid = 'uid_owner';
  const sharedId = 'ledger_tro';

  Widget wrapScreen(
    Widget child, {
    required ExpenseRepository repo,
    required _TrackingSyncEngine syncEngine,
    required Ledger ledger,
    required ValueNotifier<int> monthTotalNotifier,
    required ValueNotifier<List<MemberSpending>> memberSpendingNotifier,
  }) {
    return ProviderScope(
      overrides: [
        authStateProvider.overrideWith(
          (ref) => Stream.value(const AppUser(uid: uid, email: 'a@b.com', displayName: 'Chủ trọ')),
        ),
        expenseRepositoryProvider.overrideWithValue(repo),
        syncEngineProvider.overrideWithValue(syncEngine),
        activeLedgerProvider.overrideWith((ref) => Future.value(ledger)),
        userLedgersProvider.overrideWith((ref) {
          ref.watch(expenseUpdateSignalProvider);
          ref.watch(ledgerUpdateSignalProvider);
          return Future.value([ledger]);
        }),
        totalOwnerPendingDeleteRequestsProvider.overrideWith((ref) => Future.value(0)),
        ledgerMonthTotalProvider(sharedId).overrideWith((ref) {
          ref.watch(expenseUpdateSignalProvider);
          ref.watch(ledgerUpdateSignalProvider);
          return Future.value(monthTotalNotifier.value);
        }),
        ledgerMemberSpendingProvider(sharedId).overrideWith((ref) {
          ref.watch(expenseUpdateSignalProvider);
          ref.watch(ledgerUpdateSignalProvider);
          return Future.value(memberSpendingNotifier.value);
        }),
        ledgerPendingRequestsProvider(sharedId).overrideWith((ref) => Future.value([])),
        ledgerLastActivityTimeProvider(sharedId).overrideWith((ref) => Future.value(null)),
        ledgerActivityLogsProvider(sharedId).overrideWith((ref) => Future.value([])),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        locale: const Locale('vi', 'VN'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: child,
      ),
    );
  }

  testWidgets('Repository write and remote signal update all 5 screens without manual refresh', (tester) async {
    final db = _InMemoryRefreshDb();
    final repo = ExpenseRepository(uid: uid, ledgerId: sharedId, mockDb: db);
    final engine = _TrackingSyncEngine(repo: repo);
    final now = DateTime.now().toUtc();
    final ledger = Ledger(
      id: sharedId,
      name: 'Trọ',
      ownerUid: uid,
      type: 'shared',
      memberUids: [uid],
      members: {uid: LedgerMember(name: 'Chủ trọ', role: 'owner', joinedAt: now)},
      createdAt: now,
      updatedAt: now,
    );

    final monthTotal = ValueNotifier<int>(50000);
    final memberSpending = ValueNotifier<List<MemberSpending>>([
      const MemberSpending(uid: uid, name: 'Chủ trọ', totalVnd: 50000, percentage: 100.0),
    ]);

    // Seed initial 50.000 d item
    await repo.insert(Expense.create(
      ownerUid: uid,
      title: 'Gửi xe',
      amountVnd: 50000,
      takenAt: now.millisecondsSinceEpoch - 60000,
      ledgerId: sharedId,
      createdBy: uid,
      createdByName: 'Chủ trọ',
    ));

    // 1. TodayScreen
    await tester.pumpWidget(wrapScreen(
      const TodayScreen(),
      repo: repo,
      syncEngine: engine,
      ledger: ledger,
      monthTotalNotifier: monthTotal,
      memberSpendingNotifier: memberSpending,
    ));
    await tester.pumpAndSettle();
    expect(find.text('50.000 ₫'), findsWidgets);

    // 2. Write a new 93.000 d item and emit remote ledger signal -> TodayScreen updates automatically!
    await repo.insertFromCloud(Expense.create(
      ownerUid: 'uid_member',
      title: 'Bún bò',
      amountVnd: 93000,
      takenAt: now.millisecondsSinceEpoch - 30000,
      ledgerId: sharedId,
      createdBy: 'uid_member',
      createdByName: 'Thành viên',
    ));
    monthTotal.value = 143000;
    memberSpending.value = const [
      MemberSpending(uid: 'uid_member', name: 'Thành viên', totalVnd: 93000, percentage: 65.0),
      MemberSpending(uid: uid, name: 'Chủ trọ', totalVnd: 50000, percentage: 35.0),
    ];
    LedgerService.notifyChanged();
    await tester.pumpAndSettle();
    expect(find.text('143.000 ₫'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Bún bò'), 200);
    expect(find.text('Bún bò'), findsOneWidget);

    // 3. ExpenseListScreen shows both items & total 143.000 d
    await tester.pumpWidget(wrapScreen(
      const ExpenseListScreen(),
      repo: repo,
      syncEngine: engine,
      ledger: ledger,
      monthTotalNotifier: monthTotal,
      memberSpendingNotifier: memberSpending,
    ));
    await tester.pumpAndSettle();
    expect(find.text('143.000 ₫'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Bún bò'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Bún bò'), findsOneWidget);

    // 4. SummaryScreen shows 143.000 d
    await tester.pumpWidget(wrapScreen(
      const SummaryScreen(),
      repo: repo,
      syncEngine: engine,
      ledger: ledger,
      monthTotalNotifier: monthTotal,
      memberSpendingNotifier: memberSpending,
    ));
    await tester.pumpAndSettle();
    expect(find.text('143.000 ₫'), findsOneWidget);

    // 5. LedgersScreen shows 143.000 d and updates when signal fires
    await tester.pumpWidget(wrapScreen(
      const LedgersScreen(),
      repo: repo,
      syncEngine: engine,
      ledger: ledger,
      monthTotalNotifier: monthTotal,
      memberSpendingNotifier: memberSpending,
    ));
    await tester.pumpAndSettle();
    expect(find.text('143.000 ₫'), findsOneWidget);

    monthTotal.value = 200000;
    LedgerService.notifyChanged();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.text('200.000 ₫'), findsOneWidget);

    // 6. LedgerDetailScreen shows updated total & per-member breakdown
    await tester.pumpWidget(wrapScreen(
      const LedgerDetailScreen(ledgerId: sharedId),
      repo: repo,
      syncEngine: engine,
      ledger: ledger,
      monthTotalNotifier: monthTotal,
      memberSpendingNotifier: memberSpending,
    ));
    await tester.pumpAndSettle();
    expect(find.text('200.000 ₫'), findsOneWidget);
    expect(find.text('Thành viên'), findsWidgets);
  });

  testWidgets('RefreshIndicator exists on all 5 screens (including empty states) and triggers pull', (tester) async {
    final db = _InMemoryRefreshDb();
    final repo = ExpenseRepository(uid: uid, ledgerId: sharedId, mockDb: db);
    final engine = _TrackingSyncEngine(repo: repo);
    final now = DateTime.now().toUtc();
    final ledger = Ledger(
      id: sharedId,
      name: 'Trọ',
      ownerUid: uid,
      type: 'shared',
      memberUids: [uid],
      members: {uid: LedgerMember(name: 'Chủ trọ', role: 'owner', joinedAt: now)},
      createdAt: now,
      updatedAt: now,
    );
    final monthTotal = ValueNotifier<int>(0);
    final memberSpending = ValueNotifier<List<MemberSpending>>([]);

    final screens = <Widget>[
      const TodayScreen(),
      const ExpenseListScreen(),
      const SummaryScreen(),
      const LedgersScreen(),
    ];

    for (final screen in screens) {
      await tester.pumpWidget(wrapScreen(
        screen,
        repo: repo,
        syncEngine: engine,
        ledger: ledger,
        monthTotalNotifier: monthTotal,
        memberSpendingNotifier: memberSpending,
      ));
      await tester.pumpAndSettle();
      expect(find.byType(RefreshIndicator), findsOneWidget);
    }

    // Pull empty ExpenseListScreen -> triggers syncNow
    await tester.pumpWidget(wrapScreen(
      const ExpenseListScreen(),
      repo: repo,
      syncEngine: engine,
      ledger: ledger,
      monthTotalNotifier: monthTotal,
      memberSpendingNotifier: memberSpending,
    ));
    await tester.pumpAndSettle();
    await tester.fling(find.byType(CustomScrollView), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(engine.syncNowCalls, greaterThanOrEqualTo(1));

    // Pull LedgerDetailScreen -> triggers forcePullLedger
    await tester.pumpWidget(wrapScreen(
      const LedgerDetailScreen(ledgerId: sharedId),
      repo: repo,
      syncEngine: engine,
      ledger: ledger,
      monthTotalNotifier: monthTotal,
      memberSpendingNotifier: memberSpending,
    ));
    await tester.pumpAndSettle();
    expect(find.byType(RefreshIndicator), findsWidgets);
    await tester.fling(find.byType(ListView).first, const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(engine.forcePullCalls, 1);
  });
}

