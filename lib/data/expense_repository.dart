import 'package:sqflite/sqflite.dart';
import '../models/expense.dart';
import '../utils/date_format.dart';
import 'local_db.dart';

class ExpenseRepository {
  Future<Database> get _db async => await LocalDb.database;

  /// Inserts a new expense record locally with syncStatus = 'pending'.
  Future<void> insert(Expense expense) async {
    final db = await _db;
    await db.insert(
      LocalDb.tableExpenses,
      expense.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Updates an existing expense record locally.
  Future<void> update(Expense expense) async {
    final db = await _db;
    final updated = expense.copyWith(
      updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
      syncStatus: 'pending',
    );
    await db.update(
      LocalDb.tableExpenses,
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [expense.id],
    );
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
  }

  /// Permanently removes record from local DB (used after cloud sync confirmation).
  Future<void> hardDelete(String id) async {
    final db = await _db;
    await db.delete(
      LocalDb.tableExpenses,
      where: 'id = ?',
      whereArgs: [id],
    );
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
    int offset = 0,
    int limit = 50,
    String? category,
    String? searchQuery,
  }) async {
    final db = await _db;
    final startUtc = AppDateFormat.startOfMonthUtc(year, month);
    final endUtc = AppDateFormat.endOfMonthUtc(year, month);

    String whereClause = 'deleted = 0 AND takenAt >= ? AND takenAt <= ?';
    final List<dynamic> whereArgs = [startUtc, endUtc];

    if (category != null && category.isNotEmpty && category != 'Tất cả') {
      whereClause += ' AND category = ?';
      whereArgs.add(category);
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      whereClause += ' AND (title LIKE ? OR note LIKE ? OR address LIKE ?)';
      final query = '%${searchQuery.trim()}%';
      whereArgs.addAll([query, query, query]);
    }

    final results = await db.query(
      LocalDb.tableExpenses,
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'takenAt DESC',
      limit: limit,
      offset: offset,
    );

    return results.map((map) => Expense.fromMap(map)).toList();
  }

  /// Fetches non-deleted expenses for today.
  Future<List<Expense>> getExpensesForToday() async {
    final db = await _db;
    final startToday = AppDateFormat.startOfTodayUtc();
    final endToday = AppDateFormat.endOfTodayUtc();

    final results = await db.query(
      LocalDb.tableExpenses,
      where: 'deleted = 0 AND takenAt >= ? AND takenAt <= ?',
      whereArgs: [startToday, endToday],
      orderBy: 'takenAt DESC',
    );

    return results.map((map) => Expense.fromMap(map)).toList();
  }

  /// Fetches records requiring sync (ordered by updatedAt ASC, max batch 5) (Part 4.5).
  Future<List<Expense>> getPendingSyncExpenses({int limit = 5}) async {
    final db = await _db;
    final results = await db.query(
      LocalDb.tableExpenses,
      where: "syncStatus = 'pending'",
      orderBy: 'updatedAt ASC',
      limit: limit,
    );
    return results.map((map) => Expense.fromMap(map)).toList();
  }

  /// On app start, resets records stuck in 'syncing' back to 'pending' (Part 4.4).
  Future<int> resetStuckSyncing() async {
    final db = await _db;
    return await db.update(
      LocalDb.tableExpenses,
      {'syncStatus': 'pending'},
      where: "syncStatus = 'syncing'",
    );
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
  }

  /// Fetches expenses with lat/lng but null/empty address (for backfilling - 3.6).
  Future<List<Expense>> getExpensesWithoutAddress() async {
    final db = await _db;
    final results = await db.query(
      LocalDb.tableExpenses,
      where: "deleted = 0 AND lat IS NOT NULL AND lng IS NOT NULL AND (address IS NULL OR address = '' OR address LIKE '%,%')",
      limit: 10,
    );
    return results.map((map) => Expense.fromMap(map)).toList();
  }

  // ==========================================
  // Summary SQL Queries (Part 4.8)
  // ==========================================

  /// Total spending amount (VND) for a given month.
  Future<int> getTotalForMonth(int year, int month) async {
    final db = await _db;
    final startUtc = AppDateFormat.startOfMonthUtc(year, month);
    final endUtc = AppDateFormat.endOfMonthUtc(year, month);

    final result = await db.rawQuery('''
      SELECT SUM(amountVnd) as total
      FROM ${LocalDb.tableExpenses}
      WHERE deleted = 0 AND takenAt >= ? AND takenAt <= ?
    ''', [startUtc, endUtc]);

    return (result.first['total'] as num?)?.toInt() ?? 0;
  }

  /// Daily spending totals for a given month. Returns `Map<int, int>` (day number to total VND).
  Future<Map<int, int>> getDailyTotalsForMonth(int year, int month) async {
    final expenses = await getExpensesForMonth(year, month, limit: 1000);
    final Map<int, int> dailyTotals = {};

    for (final exp in expenses) {
      final localDate = DateTime.fromMillisecondsSinceEpoch(exp.takenAt, isUtc: true).toLocal();
      final day = localDate.day;
      dailyTotals[day] = (dailyTotals[day] ?? 0) + exp.amountVnd;
    }

    return dailyTotals;
  }

  /// Category totals for a given month. Returns `Map<String, int>` (category to total VND).
  Future<Map<String, int>> getCategoryTotalsForMonth(int year, int month) async {
    final db = await _db;
    final startUtc = AppDateFormat.startOfMonthUtc(year, month);
    final endUtc = AppDateFormat.endOfMonthUtc(year, month);

    final results = await db.rawQuery('''
      SELECT category, SUM(amountVnd) as total
      FROM ${LocalDb.tableExpenses}
      WHERE deleted = 0 AND takenAt >= ? AND takenAt <= ?
      GROUP BY category
      ORDER BY total DESC
    ''', [startUtc, endUtc]);

    final Map<String, int> categoryTotals = {};
    for (final row in results) {
      final category = row['category'] as String;
      final total = (row['total'] as num?)?.toInt() ?? 0;
      categoryTotals[category] = total;
    }
    return categoryTotals;
  }

  /// Top expenses for a given month (default limit 3).
  Future<List<Expense>> getTopExpensesForMonth(int year, int month, {int limit = 3}) async {
    final db = await _db;
    final startUtc = AppDateFormat.startOfMonthUtc(year, month);
    final endUtc = AppDateFormat.endOfMonthUtc(year, month);

    final results = await db.query(
      LocalDb.tableExpenses,
      where: 'deleted = 0 AND takenAt >= ? AND takenAt <= ?',
      whereArgs: [startUtc, endUtc],
      orderBy: 'amountVnd DESC',
      limit: limit,
    );

    return results.map((map) => Expense.fromMap(map)).toList();
  }

  /// Calculates percentage change compared to the previous month.
  /// Returns null if previous month's total is 0 (handled per 4.8 by showing no percent).
  Future<double?> getComparisonWithLastMonth(int year, int month) async {
    final currentTotal = await getTotalForMonth(year, month);

    final prevMonthDate = DateTime(year, month - 1, 1);
    final prevTotal = await getTotalForMonth(prevMonthDate.year, prevMonthDate.month);

    if (prevTotal <= 0) {
      return null;
    }

    final diff = currentTotal - prevTotal;
    return (diff / prevTotal) * 100.0;
  }

  /// Counts total records currently pending or failed sync.
  Future<int> getPendingSyncCount() async {
    final db = await _db;
    final result = await db.rawQuery('''
      SELECT COUNT(*) as count
      FROM ${LocalDb.tableExpenses}
      WHERE syncStatus IN ('pending', 'syncing', 'failed')
    ''');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Counts all non-deleted expenses in the local database.
  Future<int> getTotalCount() async {
    final db = await _db;
    final result = await db.rawQuery('''
      SELECT COUNT(*) as count
      FROM ${LocalDb.tableExpenses}
      WHERE deleted = 0
    ''');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Fetches all expenses currently in 'failed' or 'pending' state.
  Future<List<Expense>> getAllPendingOrFailedExpenses() async {
    final db = await _db;
    final results = await db.query(
      LocalDb.tableExpenses,
      where: "syncStatus IN ('pending', 'syncing', 'failed')",
      orderBy: 'updatedAt DESC',
    );
    return results.map((map) => Expense.fromMap(map)).toList();
  }

  /// Resets all failed records back to pending for manual retry (Part 4.4 & 4.5).
  Future<void> retryAllFailed() async {
    final db = await _db;
    await db.update(
      LocalDb.tableExpenses,
      {
        'syncStatus': 'pending',
        'retryCount': 0,
        'lastError': null,
      },
      where: "syncStatus = 'failed'",
    );
  }
}

