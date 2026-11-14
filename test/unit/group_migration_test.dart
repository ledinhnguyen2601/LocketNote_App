import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/local_db.dart';
import 'package:sqflite/sqflite.dart';

// Test database harness simulating SQLite table structures and queries
class FakeMigrationDatabase implements Database {
  final List<String> executedStatements = [];
  final Map<String, List<Map<String, dynamic>>> tables = {
    LocalDb.tableExpenses: [],
    LocalDb.tableLedgers: [],
    LocalDb.tableActivityLogs: [],
  };
  final Set<String> expensesColumns = {
    'id', 'ownerUid', 'title', 'amountVnd', 'category', 'note', 'takenAt',
    'lat', 'lng', 'address', 'localImagePath', 'localThumbPath', 'imageUrl',
    'imageDeleteUrl', 'thumbUrl', 'syncStatus', 'retryCount', 'lastError',
    'deleted', 'createdAt', 'updatedAt',
  };

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    executedStatements.add(sql);
    if (sql.startsWith('ALTER TABLE expenses ADD COLUMN')) {
      final parts = sql.split(' ');
      final colName = parts[5];
      expensesColumns.add(colName);
    }
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) async {
    executedStatements.add(sql);
    if (sql.startsWith('PRAGMA table_info')) {
      return expensesColumns.map((col) => {'name': col}).toList();
    }
    return [];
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
    final list = tables[table] ?? [];
    if (where != null && whereArgs != null && whereArgs.isNotEmpty) {
      if (where.contains('id = ?')) {
        return list.where((row) => row['id'] == whereArgs.first).toList();
      }
    }
    return list;
  }

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    tables[table] ??= [];
    final copy = Map<String, dynamic>.from(values);
    tables[table]!.add(copy);
    return 1;
  }

  @override
  Future<T> transaction<T>(Future<T> Function(Transaction txn) action, {bool? exclusive}) async {
    return await action(_FakeTransaction(this));
  }

  // Stubs for remaining Database methods
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTransaction implements Transaction {
  final FakeMigrationDatabase db;
  _FakeTransaction(this.db);

  @override
  Future<int> rawUpdate(String sql, [List<Object?>? arguments]) async {
    db.executedStatements.add(sql);
    final targetLedgerId = arguments?[0] as String;
    final uid = arguments?[1] as String;
    final name = arguments?[2] as String;

    int affected = 0;
    final expenses = db.tables[LocalDb.tableExpenses]!;
    for (int i = 0; i < expenses.length; i++) {
      final row = expenses[i];
      final currentLedgerId = row['ledgerId'];
      final currentOwner = row['ownerUid'];
      if ((currentLedgerId == null || currentLedgerId == '') &&
          (currentOwner == uid || currentOwner == null || currentOwner == '')) {
        final currentSync = row['syncStatus'];
        row['ledgerId'] = targetLedgerId;
        row['createdBy'] = uid;
        row['createdByName'] = name;
        row['updatedBy'] ??= uid;
        if (currentSync == 'synced') {
          row['syncStatus'] = 'pending';
        }
        affected++;
      }
    }
    return affected;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('SQLite v3 Upgrade & G9 Migration Tests', () {
    late FakeMigrationDatabase db;

    setUp(() {
      db = FakeMigrationDatabase();
    });

    test('T1: upgradeToV3 adds 7 columns and creates tables and indices', () async {
      await LocalDb.upgradeToV3(db);

      // Verify all 7 columns added to schema
      expect(db.expensesColumns.contains('ledgerId'), isTrue);
      expect(db.expensesColumns.contains('createdBy'), isTrue);
      expect(db.expensesColumns.contains('createdByName'), isTrue);
      expect(db.expensesColumns.contains('updatedBy'), isTrue);
      expect(db.expensesColumns.contains('deleteRequestByUid'), isTrue);
      expect(db.expensesColumns.contains('deleteRequestByName'), isTrue);
      expect(db.expensesColumns.contains('deleteRequestAt'), isTrue);

      // Verify DDL executed
      expect(db.executedStatements.any((s) => s.contains('CREATE TABLE IF NOT EXISTS ledgers')), isTrue);
      expect(db.executedStatements.any((s) => s.contains('CREATE TABLE IF NOT EXISTS activity_logs')), isTrue);
      expect(db.executedStatements.any((s) => s.contains('idx_expenses_ledgerId')), isTrue);
      expect(db.executedStatements.any((s) => s.contains('idx_expenses_createdBy')), isTrue);
      expect(db.executedStatements.any((s) => s.contains('idx_activity_logs_ledgerId_createdAt')), isTrue);
    });

    test('T2: migrateToPhaseC creates personal_{uid} in ledgers table', () async {
      await LocalDb.migrateToPhaseC(db, 'user_alice', 'Alice Nguyen');

      final ledgers = db.tables[LocalDb.tableLedgers]!;
      expect(ledgers.length, 1);
      final ledger = ledgers.first;
      expect(ledger['id'], 'personal_user_alice');
      expect(ledger['name'], 'Chi tiêu cá nhân');
      expect(ledger['ownerUid'], 'user_alice');
      expect(ledger['type'], 'personal');
      expect(ledger['memberUids'], jsonEncode(['user_alice']));

      final members = jsonDecode(ledger['membersJson'] as String) as Map<String, dynamic>;
      expect(members.containsKey('user_alice'), isTrue);
      expect(members['user_alice']['role'], 'owner');
      expect(members['user_alice']['name'], 'Alice Nguyen');
    });

    test('T3: migrateToPhaseC migrates legacy expenses and sets ledgerId and creator', () async {
      db.tables[LocalDb.tableExpenses]!.add({
        'id': 'exp_1',
        'ownerUid': 'user_alice',
        'title': 'Cà phê',
        'amountVnd': 35000,
        'syncStatus': 'pending',
        'ledgerId': null,
      });

      await LocalDb.migrateToPhaseC(db, 'user_alice', 'Alice Nguyen');

      final exp = db.tables[LocalDb.tableExpenses]!.first;
      expect(exp['ledgerId'], 'personal_user_alice');
      expect(exp['createdBy'], 'user_alice');
      expect(exp['createdByName'], 'Alice Nguyen');
      expect(exp['syncStatus'], 'pending');
    });

    test('T4: migrateToPhaseC transitions synced expenses to pending for cloud push', () async {
      db.tables[LocalDb.tableExpenses]!.add({
        'id': 'exp_synced',
        'ownerUid': 'user_alice',
        'title': 'Tiền xăng',
        'amountVnd': 50000,
        'syncStatus': 'synced',
        'ledgerId': null,
      });

      await LocalDb.migrateToPhaseC(db, 'user_alice', 'Alice Nguyen');

      final exp = db.tables[LocalDb.tableExpenses]!.first;
      expect(exp['ledgerId'], 'personal_user_alice');
      expect(exp['syncStatus'], 'pending', reason: 'Previously synced legacy expenses must re-push as pending copies');
    });

    test('T5: migrateToPhaseC claims unassigned/guest expenses', () async {
      db.tables[LocalDb.tableExpenses]!.add({
        'id': 'exp_guest',
        'ownerUid': null,
        'title': 'Ăn trưa khách',
        'amountVnd': 40000,
        'syncStatus': 'pending',
        'ledgerId': null,
      });

      await LocalDb.migrateToPhaseC(db, 'user_alice', 'Alice Nguyen');

      final exp = db.tables[LocalDb.tableExpenses]!.first;
      expect(exp['ledgerId'], 'personal_user_alice');
      expect(exp['createdBy'], 'user_alice');
    });

    test('T6: migrateToPhaseC is strictly idempotent and does not re-dirty synced expenses', () async {
      db.tables[LocalDb.tableExpenses]!.add({
        'id': 'exp_1',
        'ownerUid': 'user_alice',
        'title': 'Cơm trưa',
        'amountVnd': 45000,
        'syncStatus': 'synced',
        'ledgerId': null,
      });

      // First run: migrates and marks pending
      await LocalDb.migrateToPhaseC(db, 'user_alice', 'Alice Nguyen');
      expect(db.tables[LocalDb.tableExpenses]!.first['syncStatus'], 'pending');

      // Simulate SyncEngine uploading the expense to new path and marking it synced
      db.tables[LocalDb.tableExpenses]!.first['syncStatus'] = 'synced';

      // Second run: app restarts or re-login occurs
      await LocalDb.migrateToPhaseC(db, 'user_alice', 'Alice Nguyen');

      // MUST NOT be reverted back to pending!
      expect(db.tables[LocalDb.tableExpenses]!.first['syncStatus'], 'synced');
      expect(db.tables[LocalDb.tableLedgers]!.length, 1, reason: 'Ledger table must not have duplicate personal ledgers');
    });
  });
}
