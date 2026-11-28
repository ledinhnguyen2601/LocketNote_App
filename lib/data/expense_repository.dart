import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../models/expense.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../utils/date_format.dart';
import 'expense_providers.dart';
import 'local_db.dart';

class SyncDiagnosticsCounts {
  final int pendingCount;
  final int failedCount;
  final String? lastSyncError;

  const SyncDiagnosticsCounts({
    required this.pendingCount,
    required this.failedCount,
    this.lastSyncError,
  });
}

class ExpenseRepository {
  final String? _defaultUid;
  final String? _activeLedgerId;
  final Database? mockDb;

  static final StreamController<void> _changesController = StreamController<void>.broadcast();

  /// Global broadcast stream emitting on every write operation (insert, update, delete, sync state change).
  static Stream<void> get changes => _changesController.stream;

  /// Emits a repository write notification so that reactive UI providers update immediately.
  static void notifyChanged() {
    if (!_changesController.isClosed) {
      _changesController.add(null);
    }
  }

  ExpenseRepository({String? uid, String? ledgerId, this.mockDb})
      : _defaultUid = uid,
        _activeLedgerId = ledgerId;

  Future<Database> get _db async => mockDb ?? await LocalDb.database;

  void _applyLedgerOrOwnerFilter({
    required StringBuffer whereClause,
    required List<dynamic> whereArgs,
    String? uid,
  }) {
    final targetLedgerId = _activeLedgerId;
    final targetUid = uid ?? _defaultUid;

    if (targetLedgerId != null && targetLedgerId.isNotEmpty) {
      if (targetUid != null && targetLedgerId == 'personal_$targetUid') {
        whereClause.write(
            ' AND (ledgerId = ? OR ((ledgerId IS NULL OR ledgerId = "") AND (ownerUid = ? OR ownerUid IS NULL)))');
        whereArgs.addAll([targetLedgerId, targetUid]);
      } else {
        whereClause.write(' AND ledgerId = ?');
        whereArgs.add(targetLedgerId);
      }
    } else if (targetUid != null) {
      whereClause.write(' AND ownerUid = ?');
      whereArgs.add(targetUid);
    }
  }

  /// Inserts a new expense record locally with syncStatus = 'pending'.
  Future<void> insert(Expense expense) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    if (expense.takenAt > now) {
      throw ArgumentError('Không thể chọn thời điểm trong tương lai');
    }
    await _insertInternal(expense);
  }

  /// Inserts a cloud-pulled expense record locally without rejecting minor clock skew.
  Future<void> insertFromCloud(Expense expense) async {
    await _insertInternal(expense);
  }

  Future<void> _insertInternal(Expense expense) async {
    final db = await _db;
    final effectiveLedgerId = expense.ledgerId ?? _activeLedgerId;
    final toInsert = expense.copyWith(
      ownerUid: expense.ownerUid ?? _defaultUid,
      ledgerId: effectiveLedgerId,
      createdBy: expense.createdBy ?? _defaultUid,
    );

    await db.insert(
      LocalDb.tableExpenses,
      toInsert.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyChanged();
  }

  /// Updates an existing expense record locally.
  Future<void> update(Expense expense) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    if (expense.takenAt > now) {
      throw ArgumentError('Không thể chọn thời điểm trong tương lai');
    }
    final db = await _db;
    final updated = expense.copyWith(
      updatedAt: now,
      syncStatus: 'pending',
    );
    await db.update(
      LocalDb.tableExpenses,
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [expense.id],
    );
    notifyChanged();
  }

  /// Soft deletes an expense locally (sets deleted = 1, syncStatus = pending).
  Future<void> softDelete(String id) async {
    final db = await _db;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.update(
      LocalDb.tableExpenses,
      {
        'deleted': 1,
        'syncStatus': 'pending',
        'updatedAt': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyChanged();
  }

  /// Permanently removes record from local DB (used after cloud sync confirmation).
  Future<void> hardDelete(String id) async {
    final db = await _db;
    await db.delete(
      LocalDb.tableExpenses,
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyChanged();
  }

  /// Fetches an expense by its ID.
  Future<Expense?> getById(String id) async {
    final db = await _db;
    final results = await db.query(
      LocalDb.tableExpenses,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (results.isEmpty) return null;
    return Expense.fromMap(results.first);
  }

  /// Fetches paginated non-deleted expenses for a specific month with optional category/search filters.
  Future<List<Expense>> getExpensesForMonth(
    int year,
    int month, {
    String? uid,
    int offset = 0,
    int limit = 50,
    String? category,
    String? searchQuery,
  }) async {
    final db = await _db;
    final startUtc = AppDateFormat.startOfMonthUtc(year, month);
    final endUtc = AppDateFormat.endOfMonthUtc(year, month);

    final whereClause = StringBuffer('deleted = 0 AND takenAt >= ? AND takenAt <= ?');
    final List<dynamic> whereArgs = [startUtc, endUtc];

    _applyLedgerOrOwnerFilter(
      whereClause: whereClause,
      whereArgs: whereArgs,
      uid: uid,
    );

    if (category != null && category.isNotEmpty && category != 'Tất cả') {
      whereClause.write(' AND category = ?');
      whereArgs.add(category);
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      whereClause.write(' AND (title LIKE ? OR note LIKE ? OR address LIKE ?)');
      final query = '%${searchQuery.trim()}%';
      whereArgs.addAll([query, query, query]);
    }

    final results = await db.query(
      LocalDb.tableExpenses,
      where: whereClause.toString(),
      whereArgs: whereArgs,
      orderBy: 'takenAt DESC',
      limit: limit,
      offset: offset,
    );

    return results.map((map) => Expense.fromMap(map)).toList();
  }

  /// Fetches non-deleted expenses for today.
  Future<List<Expense>> getExpensesForToday({String? uid}) async {
    final db = await _db;
    final startToday = AppDateFormat.startOfTodayUtc();
    final endToday = AppDateFormat.endOfTodayUtc();

    final whereClause = StringBuffer('deleted = 0 AND takenAt >= ? AND takenAt <= ?');
    final List<dynamic> whereArgs = [startToday, endToday];

    _applyLedgerOrOwnerFilter(
      whereClause: whereClause,
      whereArgs: whereArgs,
      uid: uid,
    );

    final results = await db.query(
      LocalDb.tableExpenses,
      where: whereClause.toString(),
      whereArgs: whereArgs,
      orderBy: 'takenAt DESC',
    );

    return results.map((map) => Expense.fromMap(map)).toList();
  }

  /// Fetches records requiring sync (ordered by updatedAt ASC, max batch 5) (Part 4.5).
  Future<List<Expense>> getPendingSyncExpenses({String? uid, int limit = 5}) async {
    final db = await _db;
    final targetUid = uid ?? _defaultUid;

    String whereClause = "syncStatus = 'pending'";
    final List<dynamic> whereArgs = [];

    if (targetUid != null) {
      whereClause += ' AND (ownerUid = ? OR ownerUid IS NULL)';
      whereArgs.add(targetUid);
    }

    final results = await db.query(
      LocalDb.tableExpenses,
      where: whereClause,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      orderBy: 'updatedAt ASC',
      limit: limit,
    );
    return results.map((map) => Expense.fromMap(map)).toList();
  }

  /// On app start, resets records stuck in 'syncing' back to 'pending' (Part 4.4).
  Future<int> resetStuckSyncing() async {
    final db = await _db;
    final count = await db.update(
      LocalDb.tableExpenses,
      {'syncStatus': 'pending'},
      where: "syncStatus = 'syncing'",
    );
    if (count > 0) notifyChanged();
    return count;
  }

  /// Marks an expense as currently syncing.
  Future<void> markSyncing(String id) async {
    final db = await _db;
    await db.update(
      LocalDb.tableExpenses,
      {'syncStatus': 'syncing'},
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyChanged();
  }

  /// Marks an expense as successfully synced.
  Future<void> markSynced(
    String id, {
    String? imageUrl,
    String? imageDeleteUrl,
    String? thumbUrl,
  }) async {
    final db = await _db;
    final Map<String, dynamic> values = {
      'syncStatus': 'synced',
      'lastError': null,
      'retryCount': 0,
    };
    if (imageUrl != null) values['imageUrl'] = imageUrl;
    if (imageDeleteUrl != null) values['imageDeleteUrl'] = imageDeleteUrl;
    if (thumbUrl != null) values['thumbUrl'] = thumbUrl;

    await db.update(
      LocalDb.tableExpenses,
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyChanged();
  }

  /// Marks an expense as failed with error details and incremented retry count.
  Future<void> markFailed(String id, String error) async {
    final db = await _db;
    final expense = await getById(id);
    final count = (expense?.retryCount ?? 0) + 1;

    await db.update(
      LocalDb.tableExpenses,
      {
        'syncStatus': 'failed',
        'retryCount': count,
        'lastError': error,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyChanged();

    // Task B3 N3: Sync failure alert when retryCount >= 5 (throttled to 1/day)
    if (count >= 5) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.now();
        final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        final lastAlertDate = prefs.getString('app_last_sync_failure_alert_date');
        final notificationsEnabled = prefs.getBool('app_notifications_enabled') ?? true;
        final syncAlertsEnabled = prefs.getBool('app_sync_alerts_enabled') ?? true;

        if (notificationsEnabled && syncAlertsEnabled) {
          final showed = await NotificationService.instance.checkAndShowSyncFailure(
            failedCount: count,
            todayDateStr: todayStr,
            lastAlertDateStr: lastAlertDate,
            expenseTitle: expense?.title,
          );
          if (showed) {
            await prefs.setString('app_last_sync_failure_alert_date', todayStr);
          }
        }
      } catch (e) {
        debugPrint('[SYNC] Notification trigger error: $e');
      }
    }
  }

  /// Updates only the address field of an expense (for offline reverse geocoding backfill - 3.6).
  Future<void> updateAddress(String id, String address) async {
    final db = await _db;
    await db.update(
      LocalDb.tableExpenses,
      {'address': address},
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyChanged();
  }

  /// Fetches expenses with lat/lng but null/empty address (for backfilling - 3.6).
  Future<List<Expense>> getExpensesWithoutAddress({String? uid}) async {
    final db = await _db;
    final targetUid = uid ?? _defaultUid;

    String whereClause =
        "deleted = 0 AND lat IS NOT NULL AND lng IS NOT NULL AND (address IS NULL OR address = '' OR address LIKE '%,%')";
    final List<dynamic> whereArgs = [];

    if (targetUid != null) {
      whereClause += ' AND ownerUid = ?';
      whereArgs.add(targetUid);
    }

    final results = await db.query(
      LocalDb.tableExpenses,
      where: whereClause,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      limit: 10,
    );
    return results.map((map) => Expense.fromMap(map)).toList();
  }

  // ==========================================
  // Summary SQL Queries (Part 4.8)
  // ==========================================

  /// Total spending amount (VND) for a given month.
  Future<int> getTotalForMonth(int year, int month, {String? uid}) async {
    final db = await _db;
    final startUtc = AppDateFormat.startOfMonthUtc(year, month);
    final endUtc = AppDateFormat.endOfMonthUtc(year, month);

    final whereClause = StringBuffer('deleted = 0 AND takenAt >= ? AND takenAt <= ?');
    final List<dynamic> args = [startUtc, endUtc];

    _applyLedgerOrOwnerFilter(
      whereClause: whereClause,
      whereArgs: args,
      uid: uid,
    );

    final sql = '''
      SELECT SUM(amountVnd) as total
      FROM ${LocalDb.tableExpenses}
      WHERE ${whereClause.toString()}
    ''';

    final result = await db.rawQuery(sql, args);
    return (result.first['total'] as num?)?.toInt() ?? 0;
  }

  /// Daily spending totals for a given month. Returns `Map<int, int>` (day number to total VND).
  Future<Map<int, int>> getDailyTotalsForMonth(int year, int month, {String? uid}) async {
    final expenses = await getExpensesForMonth(year, month, uid: uid, limit: 1000);
    final Map<int, int> dailyTotals = {};

    for (final exp in expenses) {
      final localDate = DateTime.fromMillisecondsSinceEpoch(exp.takenAt, isUtc: true).toLocal();
      final day = localDate.day;
      dailyTotals[day] = (dailyTotals[day] ?? 0) + exp.amountVnd;
    }

    return dailyTotals;
  }

  /// Category totals for a given month. Returns `Map<String, int>` (category to total VND).
  Future<Map<String, int>> getCategoryTotalsForMonth(int year, int month, {String? uid}) async {
    final db = await _db;
    final startUtc = AppDateFormat.startOfMonthUtc(year, month);
    final endUtc = AppDateFormat.endOfMonthUtc(year, month);

    final whereClause = StringBuffer('deleted = 0 AND takenAt >= ? AND takenAt <= ?');
    final List<dynamic> args = [startUtc, endUtc];

    _applyLedgerOrOwnerFilter(
      whereClause: whereClause,
      whereArgs: args,
      uid: uid,
    );

    final sql = '''
      SELECT category, SUM(amountVnd) as total
      FROM ${LocalDb.tableExpenses}
      WHERE ${whereClause.toString()}
      GROUP BY category ORDER BY total DESC
    ''';

    final results = await db.rawQuery(sql, args);

    final Map<String, int> categoryTotals = {};
    for (final row in results) {
      final category = row['category'] as String;
      final total = (row['total'] as num?)?.toInt() ?? 0;
      categoryTotals[category] = total;
    }
    return categoryTotals;
  }

  /// Top expenses for a given month (default limit 3).
  Future<List<Expense>> getTopExpensesForMonth(
    int year,
    int month, {
    String? uid,
    int limit = 3,
  }) async {
    final db = await _db;
    final startUtc = AppDateFormat.startOfMonthUtc(year, month);
    final endUtc = AppDateFormat.endOfMonthUtc(year, month);

    final whereClause = StringBuffer('deleted = 0 AND takenAt >= ? AND takenAt <= ?');
    final List<dynamic> whereArgs = [startUtc, endUtc];

    _applyLedgerOrOwnerFilter(
      whereClause: whereClause,
      whereArgs: whereArgs,
      uid: uid,
    );

    final results = await db.query(
      LocalDb.tableExpenses,
      where: whereClause.toString(),
      whereArgs: whereArgs,
      orderBy: 'amountVnd DESC',
      limit: limit,
    );

    return results.map((map) => Expense.fromMap(map)).toList();
  }

  /// Calculates percentage change compared to the previous month.
  /// Returns null if previous month's total is 0 (handled per 4.8 by showing no percent).
  Future<double?> getComparisonWithLastMonth(int year, int month, {String? uid}) async {
    final currentTotal = await getTotalForMonth(year, month, uid: uid);

    final prevMonthDate = DateTime(year, month - 1, 1);
    final prevTotal = await getTotalForMonth(prevMonthDate.year, prevMonthDate.month, uid: uid);

    if (prevTotal <= 0) {
      return null;
    }

    final diff = currentTotal - prevTotal;
    return (diff / prevTotal) * 100.0;
  }

  /// Counts total records currently pending or failed sync.
  Future<int> getPendingSyncCount({String? uid}) async {
    final db = await _db;
    final targetUid = uid ?? _defaultUid;

    String sql = '''
      SELECT COUNT(*) as count
      FROM ${LocalDb.tableExpenses}
      WHERE syncStatus IN ('pending', 'syncing', 'failed')
    ''';
    final List<dynamic> args = [];

    if (targetUid != null) {
      sql += ' AND (ownerUid = ? OR ownerUid IS NULL)';
      args.add(targetUid);
    }

    final result = await db.rawQuery(sql, args.isNotEmpty ? args : null);
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Counts all non-deleted expenses in the local database.
  Future<int> getTotalCount({String? uid}) async {
    final db = await _db;
    final whereClause = StringBuffer('deleted = 0');
    final List<dynamic> args = [];

    _applyLedgerOrOwnerFilter(
      whereClause: whereClause,
      whereArgs: args,
      uid: uid,
    );

    final sql = '''
      SELECT COUNT(*) as count
      FROM ${LocalDb.tableExpenses}
      WHERE ${whereClause.toString()}
    ''';

    final result = await db.rawQuery(sql, args.isNotEmpty ? args : null);
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Counts pending delete requests for the specified ledger (G3).
  Future<int> getPendingDeleteRequestsCount(String ledgerId) async {
    final db = await _db;
    final result = await db.rawQuery('''
      SELECT COUNT(*) as count
      FROM ${LocalDb.tableExpenses}
      WHERE deleted = 0 
        AND ledgerId = ? 
        AND deleteRequestByUid IS NOT NULL 
        AND deleteRequestByUid != ''
    ''', [ledgerId]);
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Sets a deleteRequest on an expense and marks it pending for cloud sync (G2, G3).
  Future<void> setDeleteRequest(String id, DeleteRequest deleteRequest) async {
    final db = await _db;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.update(
      LocalDb.tableExpenses,
      {
        'deleteRequestByUid': deleteRequest.byUid,
        'deleteRequestByName': deleteRequest.byName,
        'deleteRequestAt': deleteRequest.at.millisecondsSinceEpoch,
        'syncStatus': 'pending',
        'updatedAt': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyChanged();
  }

  /// Clears the deleteRequest from an expense (e.g. owner rejection or requester cancellation) (G3).
  Future<void> clearDeleteRequest(String id) async {
    final db = await _db;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.update(
      LocalDb.tableExpenses,
      {
        'deleteRequestByUid': null,
        'deleteRequestByName': null,
        'deleteRequestAt': null,
        'syncStatus': 'pending',
        'updatedAt': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyChanged();
  }

  /// Runs Phase C database migration for the user (G9).
  Future<void> migrateToPhaseC(String uid, {String? displayName}) async {
    final db = await _db;
    await LocalDb.migrateToPhaseC(db, uid, displayName ?? 'Tôi');
    notifyChanged();
  }

  /// Member spending breakdown for a given month in a shared ledger (G8).
  Future<Map<String, int>> getMemberTotalsForMonth(
    int year,
    int month, {
    String? ledgerId,
  }) async {
    final db = await _db;
    final startUtc = AppDateFormat.startOfMonthUtc(year, month);
    final endUtc = AppDateFormat.endOfMonthUtc(year, month);
    final targetLedgerId = ledgerId ?? _activeLedgerId;

    if (targetLedgerId == null || targetLedgerId.isEmpty) return {};

    final results = await db.rawQuery('''
      SELECT createdBy, createdByName, SUM(amountVnd) as total
      FROM ${LocalDb.tableExpenses}
      WHERE deleted = 0 
        AND takenAt >= ? 
        AND takenAt <= ?
        AND ledgerId = ?
      GROUP BY createdBy
      ORDER BY total DESC
    ''', [startUtc, endUtc, targetLedgerId]);

    final Map<String, int> map = {};
    for (final row in results) {
      final key = (row['createdByName'] as String?)?.trim().isNotEmpty == true
          ? (row['createdByName'] as String).trim()
          : ((row['createdBy'] as String?) ?? 'Thành viên');
      map[key] = (row['total'] as num?)?.toInt() ?? 0;
    }
    return map;
  }

  /// Queries aggregate pending/syncing count, failed count, and newest failed error
  /// across ALL ledgers the user belongs to (without 5-item limit) (R2, R3).
  Future<SyncDiagnosticsCounts> getSyncDiagnosticsCounts({required String uid}) async {
    final db = await _db;

    // 1. Find all ledgers the user belongs to
    final ledgerRows = await db.query(LocalDb.tableLedgers);
    final userLedgerIds = <String>{'personal_$uid'};

    for (final row in ledgerRows) {
      final ownerUid = row['ownerUid'] as String?;
      final type = row['type'] as String?;
      final ledgerId = row['id'] as String;
      if (ownerUid == uid) {
        userLedgerIds.add(ledgerId);
      } else if (type == 'shared') {
        final membersJson = row['membersJson'] as String?;
        if (membersJson != null && membersJson.contains(uid)) {
          userLedgerIds.add(ledgerId);
        }
      }
    }

    final placeholders = List.filled(userLedgerIds.length, '?').join(', ');
    final whereScope = '(ownerUid = ? OR ownerUid IS NULL OR ledgerId IN ($placeholders))';
    final argsScope = [uid, ...userLedgerIds];

    // 2. Query pending / syncing count
    final pendingResult = await db.rawQuery(
      'SELECT COUNT(*) as count FROM ${LocalDb.tableExpenses} WHERE syncStatus IN ("pending", "syncing") AND $whereScope',
      argsScope,
    );
    final pendingCount = Sqflite.firstIntValue(pendingResult) ?? 0;

    // 3. Query failed count
    final failedResult = await db.rawQuery(
      'SELECT COUNT(*) as count FROM ${LocalDb.tableExpenses} WHERE syncStatus = "failed" AND $whereScope',
      argsScope,
    );
    final failedCount = Sqflite.firstIntValue(failedResult) ?? 0;

    // 4. Query newest failed record's lastError
    String? lastError;
    final failedRows = await db.rawQuery(
      'SELECT lastError FROM ${LocalDb.tableExpenses} WHERE syncStatus = "failed" AND lastError IS NOT NULL AND $whereScope ORDER BY updatedAt DESC LIMIT 1',
      argsScope,
    );
    if (failedRows.isNotEmpty) {
      lastError = failedRows.first['lastError'] as String?;
    }

    return SyncDiagnosticsCounts(
      pendingCount: pendingCount,
      failedCount: failedCount,
      lastSyncError: lastError,
    );
  }

  /// Fetches all expenses currently in 'failed' or 'pending' state.
  Future<List<Expense>> getAllPendingOrFailedExpenses({String? uid}) async {
    final db = await _db;
    final targetUid = uid ?? _defaultUid;

    String whereClause = "syncStatus IN ('pending', 'syncing', 'failed')";
    final List<dynamic> whereArgs = [];

    if (targetUid != null) {
      whereClause += ' AND (ownerUid = ? OR ownerUid IS NULL)';
      whereArgs.add(targetUid);
    }

    final results = await db.query(
      LocalDb.tableExpenses,
      where: whereClause,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      orderBy: 'updatedAt DESC',
    );
    return results.map((map) => Expense.fromMap(map)).toList();
  }

  /// Resets all failed records back to pending for manual retry (Part 4.4 & 4.5).
  Future<void> retryAllFailed({String? uid}) async {
    final db = await _db;
    final targetUid = uid ?? _defaultUid;

    String whereClause = "syncStatus = 'failed'";
    final List<dynamic> whereArgs = [];

    if (targetUid != null) {
      whereClause += ' AND ownerUid = ?';
      whereArgs.add(targetUid);
    }

    await db.update(
      LocalDb.tableExpenses,
      {
        'syncStatus': 'pending',
        'retryCount': 0,
        'lastError': null,
      },
      where: whereClause,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
    );
    notifyChanged();
  }

  /// Assigns unowned rows to the first user logging in after migration.
  Future<int> claimUnassignedExpenses(String uid) async {
    final count = await LocalDb.claimUnassignedExpenses(uid);
    if (count > 0) notifyChanged();
    return count;
  }
}

final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  final user = ref.watch(authStateProvider).value;
  final activeId = ref.watch(activeLedgerIdProvider);
  return ExpenseRepository(
    uid: user?.uid,
    ledgerId: activeId.isNotEmpty
        ? activeId
        : (user != null ? 'personal_${user.uid}' : null),
  );
});
