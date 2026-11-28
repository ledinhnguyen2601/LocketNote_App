import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/expense_repository.dart';
import 'package:locket_note/data/local_db.dart';
import 'package:locket_note/models/activity_log.dart';
import 'package:locket_note/models/app_settings.dart';
import 'package:locket_note/models/expense.dart';
import 'package:locket_note/models/ledger.dart';
import 'package:locket_note/services/auth_service.dart';
import 'package:locket_note/services/firestore_service.dart';
import 'package:locket_note/services/imgbb_service.dart';
import 'package:locket_note/services/ledger_service.dart';
import 'package:locket_note/services/sync_engine.dart';
import 'package:sqflite/sqflite.dart';

class _InMemoryPullDb implements Database {
  final Map<String, Map<String, dynamic>> ledgers = {};
  final Map<String, Map<String, dynamic>> expenses = {};
  final Map<String, Map<String, dynamic>> activityLogs = {};

  Map<String, Map<String, dynamic>> _table(String name) {
    if (name == LocalDb.tableLedgers) return ledgers;
    if (name == LocalDb.tableExpenses) return expenses;
    if (name == LocalDb.tableActivityLogs) return activityLogs;
    return {};
  }

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    final store = _table(table);
    final id = values['id'] as String;
    if (conflictAlgorithm == ConflictAlgorithm.ignore && store.containsKey(id)) {
      return 0;
    }
    store[id] = Map<String, dynamic>.from(values);
    return 1;
  }

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    final store = _table(table);
    if (where == 'id = ?' && whereArgs != null && whereArgs.isNotEmpty) {
      final id = whereArgs.first as String;
      final existing = store[id];
      if (existing == null) return 0;
      existing.addAll(values);
      return 1;
    }
    if (where == "syncStatus = 'syncing'") {
      int count = 0;
      for (final row in store.values) {
        if (row['syncStatus'] == 'syncing') {
          row['syncStatus'] = values['syncStatus'];
          count++;
        }
      }
      return count;
    }
    return 0;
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
    final store = _table(table);
    Iterable<Map<String, dynamic>> rows = store.values;

    if (where != null && whereArgs != null && whereArgs.isNotEmpty) {
      if (where == 'id = ?') {
        rows = rows.where((r) => r['id'] == whereArgs.first);
      } else if (where.contains("syncStatus = 'pending'")) {
        rows = rows.where((r) => r['syncStatus'] == 'pending');
      } else if (where.contains('deleted = 0 AND takenAt >= ? AND takenAt <= ?')) {
        final start = whereArgs[0] as int;
        final end = whereArgs[1] as int;
        rows = rows.where((r) =>
            (r['deleted'] == 0 || r['deleted'] == false) &&
            (r['takenAt'] as int) >= start &&
            (r['takenAt'] as int) <= end);
        if (where.contains('AND ledgerId = ?')) {
          final lid = whereArgs[2] as String;
          rows = rows.where((r) => r['ledgerId'] == lid);
        }
      }
    }

    final list = rows.map((r) => Map<String, Object?>.from(r)).toList();
    if (limit != null && list.length > limit) {
      return list.sublist(0, limit);
    }
    return list;
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) async {
    if (sql.contains('COUNT(*)')) {
      return [
        {'count': expenses.values.where((r) => r['deleted'] == 0).length}
      ];
    }
    return [];
  }

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) async {
    return action(_FakeTransaction(this));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTransaction implements Transaction {
  final _InMemoryPullDb _db;
  _FakeTransaction(this._db);

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) =>
      _db.insert(table, values,
          nullColumnHack: nullColumnHack, conflictAlgorithm: conflictAlgorithm);

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) =>
      _db.update(table, values,
          where: where,
          whereArgs: whereArgs,
          conflictAlgorithm: conflictAlgorithm);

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
  }) =>
      _db.query(table,
          distinct: distinct,
          columns: columns,
          where: where,
          whereArgs: whereArgs,
          groupBy: groupBy,
          having: having,
          orderBy: orderBy,
          limit: limit,
          offset: offset);

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) =>
      _db.rawQuery(sql, arguments);

  @override
  Future<int> rawUpdate(String sql, [List<Object?>? arguments]) async => 0;

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeConnectivity implements Connectivity {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      [ConnectivityResult.wifi];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeImgbbService extends ImgbbService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFirestoreService extends FirestoreService {
  final StreamController<List<Ledger>> ledgersStreamController =
      StreamController<List<Ledger>>.broadcast();
  final Map<String, StreamController<List<Expense>>> expenseStreamControllers = {};
  final Map<String, StreamController<List<ActivityLog>>> logStreamControllers = {};

  final List<Map<String, dynamic>> savedExpensesToLedger = [];
  List<Expense> catchUpExpensesResult = [];
  List<ActivityLog> catchUpLogsResult = [];
  Ledger? fetchedLedgerResult;

  _FakeFirestoreService() : super(firestore: null);

  @override
  bool get isAvailable => true;

  @override
  Future<void> ensureLedgerExists(Ledger ledger, {int maxRetries = 3}) async {}

  @override
  Future<void> saveExpenseToLedger(String ledgerId, Expense expense) async {
    savedExpensesToLedger.add({
      'ledgerId': ledgerId,
      'expense': expense,
    });
  }

  @override
  Future<Ledger?> fetchLedger(String ledgerId) async => fetchedLedgerResult;

  @override
  Stream<List<Ledger>> watchUserLedgers(String uid) =>
      ledgersStreamController.stream;

  @override
  Stream<List<Expense>> watchLedgerExpenses(String ledgerId) {
    return expenseStreamControllers
        .putIfAbsent(ledgerId, () => StreamController<List<Expense>>.broadcast())
        .stream;
  }

  @override
  Stream<List<ActivityLog>> watchLedgerLogs(String ledgerId, {int limit = 100}) {
    return logStreamControllers
        .putIfAbsent(ledgerId, () => StreamController<List<ActivityLog>>.broadcast())
        .stream;
  }

  @override
  Future<List<Expense>> catchUpExpenses(
    String ledgerId,
    int lastPulledAt, {
    bool throwOnError = false,
  }) async {
    return catchUpExpensesResult
        .where((e) => e.ledgerId == ledgerId && e.updatedAt > lastPulledAt)
        .toList();
  }

  @override
  Future<List<ActivityLog>> catchUpActivityLogs(
    String ledgerId,
    int lastPulledAt, {
    bool throwOnError = false,
  }) async {
    return catchUpLogsResult
        .where((l) => l.ledgerId == ledgerId && l.createdAt.millisecondsSinceEpoch > lastPulledAt)
        .toList();
  }
}

void main() {
  const ownerUid = 'owner_uid_1';
  const memberUid = 'member_uid_2';
  const sharedLedgerId = '3dbd0865-ca49-4d5d-addd-2943a7f887bb';

  late _InMemoryPullDb db;
  late _FakeFirestoreService fakeFs;
  late LedgerService ledgerService;
  late ExpenseRepository repo;
  late SyncEngine syncEngine;

  setUp(() async {
    db = _InMemoryPullDb();
    fakeFs = _FakeFirestoreService();
    ledgerService = LedgerService(mockDb: db);
    repo = ExpenseRepository(
      uid: ownerUid,
      ledgerId: sharedLedgerId,
      mockDb: db,
    );
    syncEngine = SyncEngine(
      repo: repo,
      imgbb: _FakeImgbbService(),
      firestore: fakeFs,
      connectivity: _FakeConnectivity(),
      ledgerService: ledgerService,
      mockDb: db,
    );

    final initialLedger = Ledger(
      id: sharedLedgerId,
      name: 'Trọ',
      ownerUid: ownerUid,
      type: 'shared',
      memberUids: [ownerUid],
      members: {
        ownerUid: LedgerMember(
          name: 'Chủ trọ',
          role: 'owner',
          joinedAt: DateTime.utc(2026, 11, 1),
        ),
      },
      createdAt: DateTime.utc(2026, 11, 1),
      updatedAt: DateTime.utc(2026, 11, 1),
    );
    await db.insert(LocalDb.tableLedgers, initialLedger.toMap());
  });

  tearDown(() async {
    syncEngine.dispose();
    await fakeFs.ledgersStreamController.close();
    for (final c in fakeFs.expenseStreamControllers.values) {
      await c.close();
    }
    for (final c in fakeFs.logStreamControllers.values) {
      await c.close();
    }
  });

  test('Remote member added to ledger document updates local member count', () async {
    syncEngine.startUserForegroundListeners(ownerUid);

    final updatedLedger = Ledger(
      id: sharedLedgerId,
      name: 'Trọ',
      ownerUid: ownerUid,
      type: 'shared',
      memberUids: [ownerUid, memberUid],
      members: {
        ownerUid: LedgerMember(
          name: 'Chủ trọ',
          role: 'owner',
          joinedAt: DateTime.utc(2026, 11, 1),
        ),
        memberUid: LedgerMember(
          name: 'Bạn cùng phòng',
          role: 'member',
          joinedAt: DateTime.utc(2026, 11, 2),
        ),
      },
      createdAt: DateTime.utc(2026, 11, 1),
      updatedAt: DateTime.utc(2026, 11, 2),
    );

    fakeFs.ledgersStreamController.add([updatedLedger]);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final localLedgers = await ledgerService.getLocalUserLedgers(ownerUid);
    expect(localLedgers.length, 1);
    expect(localLedgers.first.memberCount, 2);
    expect(localLedgers.first.members[memberUid]?.name, 'Bạn cùng phòng');
  });

  test('Remote expense of another member appears in local list and per-member totals', () async {
    final now = DateTime.now().toUtc();
    final remoteExpense = Expense(
      id: 'exp_remote_member_1',
      ownerUid: memberUid,
      title: 'Tiền nước',
      amountVnd: 120000,
      category: 'Hóa đơn',
      takenAt: now.millisecondsSinceEpoch,
      syncStatus: 'synced',
      createdAt: now.millisecondsSinceEpoch,
      updatedAt: now.millisecondsSinceEpoch,
      ledgerId: sharedLedgerId,
      createdBy: memberUid,
      createdByName: 'Bạn cùng phòng',
    );

    fakeFs.catchUpExpensesResult = [remoteExpense];
    await syncEngine.catchUpUserLedgers(ownerUid);

    final monthExpenses = await repo.getExpensesForMonth(now.year, now.month);
    expect(monthExpenses.any((e) => e.id == 'exp_remote_member_1'), isTrue);

    final perMemberTotals = <String, int>{};
    for (final e in monthExpenses) {
      final creator = e.createdBy ?? '';
      perMemberTotals[creator] = (perMemberTotals[creator] ?? 0) + e.amountVnd;
    }
    expect(perMemberTotals[memberUid], 120000);
  });

  test('Remote delete request marks the local expense', () async {
    final now = DateTime.now().toUtc();
    final initialExpense = Expense(
      id: 'exp_del_req_1',
      ownerUid: memberUid,
      title: 'Bánh mì',
      amountVnd: 25000,
      takenAt: now.millisecondsSinceEpoch - 60000,
      syncStatus: 'synced',
      createdAt: now.millisecondsSinceEpoch - 60000,
      updatedAt: now.millisecondsSinceEpoch - 60000,
      ledgerId: sharedLedgerId,
      createdBy: memberUid,
      createdByName: 'Bạn cùng phòng',
    );
    await syncEngine.mergeCloudExpense(initialExpense);

    final withDeleteReq = initialExpense.copyWith(
      updatedAt: now.millisecondsSinceEpoch,
      deleteRequest: DeleteRequest(
        byUid: memberUid,
        byName: 'Bạn cùng phòng',
        at: now,
      ),
    );
    await syncEngine.mergeCloudExpense(withDeleteReq);

    final local = await repo.getById('exp_del_req_1');
    expect(local, isNotNull);
    expect(local!.hasDeleteRequest, isTrue);
    expect(local.deleteRequest!.byUid, memberUid);
  });

  test('Expense saved in shared ledger carries ledgerId and pushes to ledgers/{id}/expenses', () async {
    final now = DateTime.now().toUtc();
    final localExp = Expense.create(
      ownerUid: ownerUid,
      title: 'Tiền điện',
      amountVnd: 350000,
      category: 'Hóa đơn',
      takenAt: now.millisecondsSinceEpoch - 5000,
      ledgerId: sharedLedgerId,
      createdBy: ownerUid,
      createdByName: 'Chủ trọ',
    );
    await repo.insert(localExp);

    await syncEngine.syncNow(
      user: const AppUser(uid: ownerUid, email: 'owner@test.com', displayName: 'Chủ trọ'),
      settings: const AppSettings(),
      isManual: true,
    );

    expect(fakeFs.savedExpensesToLedger.length, 1);
    expect(fakeFs.savedExpensesToLedger.first['ledgerId'], sharedLedgerId);
    final pushed = fakeFs.savedExpensesToLedger.first['expense'] as Expense;
    expect(pushed.id, localExp.id);
    expect(pushed.ledgerId, sharedLedgerId);
  });

  test('Same expense is not duplicated after repeated catch-up', () async {
    final now = DateTime.now().toUtc();
    final remoteExpense = Expense(
      id: 'exp_no_dup_1',
      ownerUid: memberUid,
      title: 'Gửi xe',
      amountVnd: 15000,
      takenAt: now.millisecondsSinceEpoch - 10000,
      syncStatus: 'synced',
      createdAt: now.millisecondsSinceEpoch - 10000,
      updatedAt: now.millisecondsSinceEpoch,
      ledgerId: sharedLedgerId,
      createdBy: memberUid,
      createdByName: 'Bạn cùng phòng',
    );

    fakeFs.catchUpExpensesResult = [remoteExpense];
    await syncEngine.catchUpUserLedgers(ownerUid);
    await syncEngine.catchUpUserLedgers(ownerUid);

    final list = await repo.getExpensesForMonth(now.year, now.month);
    expect(list.where((e) => e.id == 'exp_no_dup_1').length, 1);
    expect(db.expenses.length, 1);
  });
}

