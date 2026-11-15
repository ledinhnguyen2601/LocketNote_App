import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/expense_repository.dart';
import 'package:locket_note/data/local_db.dart';
import 'package:sqflite/sqflite.dart';

class FakeDiagnosticsDatabase implements Database {
  final Map<String, List<Map<String, dynamic>>> tables = {
    LocalDb.tableExpenses: [],
    LocalDb.tableLedgers: [],
    LocalDb.tableActivityLogs: [],
  };

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    final lower = sql.toLowerCase();

    // Query for failed count or pending count
    if (lower.contains('count(*)')) {
      final expenses = tables[LocalDb.tableExpenses]!;
      int count = 0;
      if (lower.contains('"failed"') || lower.contains("'failed'")) {
        count = expenses.where((e) => e['syncStatus'] == 'failed').length;
      } else if (lower.contains('"pending"') || lower.contains("'pending'")) {
        count = expenses.where((e) => e['syncStatus'] == 'pending' || e['syncStatus'] == 'syncing').length;
      }
      return [
        {'count': count}
      ];
    }

    // Query for newest failed record's lastError
    if (lower.contains('select lasterror from')) {
      final expenses = tables[LocalDb.tableExpenses]!;
      final failed = expenses
          .where((e) => e['syncStatus'] == 'failed' && e['lastError'] != null)
          .toList();
      failed.sort((a, b) => (b['updatedAt'] as int).compareTo(a['updatedAt'] as int));
      if (failed.isNotEmpty) {
        return [
          {'lastError': failed.first['lastError']}
        ];
      }
      return [];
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
    final rows = tables[table] ?? [];
    return List<Map<String, Object?>>.from(rows);
  }

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    tables[table]?.add(Map<String, dynamic>.from(values));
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
    return 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Diagnostics Aggregation Tests (R2, R3)', () {
    late FakeDiagnosticsDatabase fakeDb;
    late ExpenseRepository repo;
    const testUid = 'user_worker_1';

    setUp(() {
      fakeDb = FakeDiagnosticsDatabase();
      repo = ExpenseRepository(uid: testUid, mockDb: fakeDb);
    });

    test('1 failed record produces "1 lỗi" and displays corresponding error text', () async {
      // Add personal ledger
      fakeDb.tables[LocalDb.tableLedgers]!.add({
        'id': 'personal_$testUid',
        'name': 'Sổ cá nhân',
        'ownerUid': testUid,
        'type': 'personal',
        'memberUids': testUid,
        'membersJson': jsonEncode({
          testUid: {'name': 'Worker', 'role': 'owner', 'joinedAt': 1700000000000}
        }),
        'createdAt': 1700000000000,
        'updatedAt': 1700000000000,
      });

      // Insert 1 failed expense with specific error text
      const expectedError = '[permission-denied] ledgers/personal_user_worker_1/expenses/exp_01 (set): The caller does not have permission';
      fakeDb.tables[LocalDb.tableExpenses]!.add({
        'id': 'exp_01',
        'ownerUid': testUid,
        'ledgerId': 'personal_$testUid',
        'title': 'Cà phê',
        'amountVnd': 35000,
        'category': 'Ăn uống',
        'takenAt': 1700000000000,
        'syncStatus': 'failed',
        'retryCount': 1,
        'lastError': expectedError,
        'deleted': 0,
        'createdAt': 1700000000000,
        'updatedAt': 1700000005000,
      });

      final counts = await repo.getSyncDiagnosticsCounts(uid: testUid);

      // Verify failed count is exactly 1
      expect(counts.failedCount, equals(1));
      expect(counts.pendingCount, equals(0));

      // Verify formatted diagnostics string produces "1 lỗi"
      final queueDisplay = '${counts.pendingCount} chờ / ${counts.failedCount} lỗi';
      expect(queueDisplay, contains('1 lỗi'));

      // Verify displays corresponding error text
      expect(counts.lastSyncError, equals(expectedError));
    });

    test('Aggregates multiple failed and pending records across multiple ledgers', () async {
      fakeDb.tables[LocalDb.tableLedgers]!.add({
        'id': 'personal_$testUid',
        'name': 'Sổ cá nhân',
        'ownerUid': testUid,
        'type': 'personal',
        'memberUids': testUid,
        'membersJson': jsonEncode({}),
        'createdAt': 1700000000000,
        'updatedAt': 1700000000000,
      });
      fakeDb.tables[LocalDb.tableLedgers]!.add({
        'id': 'ledger_shared_01',
        'name': 'Nhà trọ',
        'ownerUid': testUid,
        'type': 'shared',
        'memberUids': '$testUid,user_2',
        'membersJson': jsonEncode({
          testUid: {'name': 'Worker', 'role': 'owner'},
          'user_2': {'name': 'Alice', 'role': 'member'},
        }),
        'createdAt': 1700000000000,
        'updatedAt': 1700000000000,
      });

      // 3 pending items across both ledgers
      for (int i = 1; i <= 3; i++) {
        fakeDb.tables[LocalDb.tableExpenses]!.add({
          'id': 'exp_pending_$i',
          'ownerUid': testUid,
          'ledgerId': i.isEven ? 'ledger_shared_01' : 'personal_$testUid',
          'title': 'Khoản chi $i',
          'amountVnd': 50000,
          'syncStatus': 'pending',
          'lastError': null,
          'updatedAt': 1700000000000 + i,
        });
      }

      // 2 failed items across both ledgers with different timestamps
      fakeDb.tables[LocalDb.tableExpenses]!.add({
        'id': 'exp_failed_old',
        'ownerUid': testUid,
        'ledgerId': 'personal_$testUid',
        'title': 'Cũ',
        'amountVnd': 20000,
        'syncStatus': 'failed',
        'lastError': 'Lỗi cũ',
        'updatedAt': 1700000010000,
      });
      fakeDb.tables[LocalDb.tableExpenses]!.add({
        'id': 'exp_failed_new',
        'ownerUid': testUid,
        'ledgerId': 'ledger_shared_01',
        'title': 'Mới',
        'amountVnd': 90000,
        'syncStatus': 'failed',
        'lastError': 'Lỗi mới nhất',
        'updatedAt': 1700000020000,
      });

      final counts = await repo.getSyncDiagnosticsCounts(uid: testUid);

      expect(counts.pendingCount, equals(3));
      expect(counts.failedCount, equals(2));
      final queueDisplay = '${counts.pendingCount} chờ / ${counts.failedCount} lỗi';
      expect(queueDisplay, equals('3 chờ / 2 lỗi'));
      // Shows newest error
      expect(counts.lastSyncError, equals('Lỗi mới nhất'));
    });
  });
}
