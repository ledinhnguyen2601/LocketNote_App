import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../models/activity_log.dart';
import '../models/expense.dart';
import '../models/ledger.dart';
import '../services/auth_service.dart';
import '../utils/date_format.dart';
import 'expense_providers.dart';
import 'local_db.dart';

/// Manages the currently selected tab in MainHomeScreen:
/// 0: Hôm nay, 1: Danh sách, 2: Tổng kết, 3: Nhóm
class HomeTabIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setIndex(int index) => state = index;
}

final homeTabIndexProvider = NotifierProvider<HomeTabIndexNotifier, int>(HomeTabIndexNotifier.new);

/// Represents spending aggregated per member in a ledger for a given month.
class MemberSpending {
  final String uid;
  final String name;
  final int totalVnd;
  final double percentage; // 0.0 to 100.0

  const MemberSpending({
    required this.uid,
    required this.name,
    required this.totalVnd,
    required this.percentage,
  });
}

/// Helper class containing small, optimized repository read queries for ledgers (G12).
class LedgerQueries {
  /// Counts all pending delete requests across all ledgers owned by [ownerUid].
  static Future<int> countOwnerPendingDeleteRequests(String ownerUid) async {
    final db = await LocalDb.database;

    // First find all ledger IDs owned by this user
    final ledgerRows = await db.query(
      LocalDb.tableLedgers,
      columns: ['id'],
      where: 'ownerUid = ?',
      whereArgs: [ownerUid],
    );

    if (ledgerRows.isEmpty) return 0;

    final ownedIds = ledgerRows.map((r) => r['id'] as String).toList();
    final placeholders = List.filled(ownedIds.length, '?').join(',');

    final result = await db.rawQuery('''
      SELECT COUNT(*) as count
      FROM ${LocalDb.tableExpenses}
      WHERE deleted = 0
        AND ledgerId IN ($placeholders)
        AND deleteRequestByUid IS NOT NULL
        AND deleteRequestByUid != ''
    ''', ownedIds);

    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Counts pending delete requests for a specific [ledgerId].
  static Future<int> countLedgerPendingDeleteRequests(String ledgerId) async {
    final db = await LocalDb.database;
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

  /// Calculates total spending (VND) for [ledgerId] in the given month (defaults to current month).
  static Future<int> getLedgerMonthTotal({
    required String ledgerId,
    DateTime? monthDateTime,
  }) async {
    final dt = monthDateTime ?? DateTime.now();
    final startMs = AppDateFormat.startOfMonthUtc(dt.year, dt.month);
    final endMs = AppDateFormat.endOfMonthUtc(dt.year, dt.month);

    final db = await LocalDb.database;
    final result = await db.rawQuery('''
      SELECT COALESCE(SUM(amountVnd), 0) as total
      FROM ${LocalDb.tableExpenses}
      WHERE deleted = 0
        AND ledgerId = ?
        AND takenAt >= ?
        AND takenAt <= ?
    ''', [ledgerId, startMs, endMs]);

    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Computes "Ai chi bao nhiêu" per-member spending for [ledgerId] in the given month.
  static Future<List<MemberSpending>> getLedgerMemberSpending({
    required String ledgerId,
    required Ledger? ledger,
    DateTime? monthDateTime,
  }) async {
    final dt = monthDateTime ?? DateTime.now();
    final startMs = AppDateFormat.startOfMonthUtc(dt.year, dt.month);
    final endMs = AppDateFormat.endOfMonthUtc(dt.year, dt.month);

    final db = await LocalDb.database;
    final rows = await db.rawQuery('''
      SELECT 
        createdBy,
        createdByName,
        COALESCE(SUM(amountVnd), 0) as total
      FROM ${LocalDb.tableExpenses}
      WHERE deleted = 0
        AND ledgerId = ?
        AND takenAt >= ?
        AND takenAt <= ?
      GROUP BY createdBy
      ORDER BY total DESC
    ''', [ledgerId, startMs, endMs]);

    int grandTotal = 0;
    final spendingMap = <String, int>{};
    final nameMap = <String, String>{};

    for (final row in rows) {
      final uid = (row['createdBy'] as String?) ?? '';
      final name = (row['createdByName'] as String?) ?? '';
      final total = (row['total'] as int?) ?? 0;
      spendingMap[uid] = total;
      if (name.isNotEmpty) nameMap[uid] = name;
      grandTotal += total;
    }

    final membersList = <MemberSpending>[];

    // Ensure all known ledger members are included even if they spent 0
    if (ledger != null && ledger.members.isNotEmpty) {
      for (final entry in ledger.members.entries) {
        final uid = entry.key;
        final member = entry.value;
        final total = spendingMap[uid] ?? 0;
        final pct = grandTotal > 0 ? (total / grandTotal * 100.0) : 0.0;
        membersList.add(MemberSpending(
          uid: uid,
          name: member.name.isNotEmpty ? member.name : (nameMap[uid] ?? 'Thành viên'),
          totalVnd: total,
          percentage: pct,
        ));
      }
    } else {
      for (final entry in spendingMap.entries) {
        final uid = entry.key;
        final total = entry.value;
        final pct = grandTotal > 0 ? (total / grandTotal * 100.0) : 0.0;
        membersList.add(MemberSpending(
          uid: uid,
          name: nameMap[uid] ?? (uid.isNotEmpty ? uid : 'Người chi'),
          totalVnd: total,
          percentage: pct,
        ));
      }
    }

    // Sort highest spending first
    membersList.sort((a, b) => b.totalVnd.compareTo(a.totalVnd));
    return membersList;
  }

  /// Fetches all active pending delete requests for [ledgerId].
  static Future<List<Expense>> getPendingRequestsForLedger(String ledgerId) async {
    final db = await LocalDb.database;
    final rows = await db.query(
      LocalDb.tableExpenses,
      where: 'deleted = 0 AND ledgerId = ? AND deleteRequestByUid IS NOT NULL AND deleteRequestByUid != ?',
      whereArgs: [ledgerId, ''],
      orderBy: 'deleteRequestAt DESC, updatedAt DESC',
    );
    return rows.map((r) => Expense.fromMap(r)).toList();
  }

  /// Fetches all pending delete requests across all ledgers owned by [ownerUid].
  static Future<List<Expense>> getAllPendingRequestsForOwner(String ownerUid) async {
    final db = await LocalDb.database;
    final ledgerRows = await db.query(
      LocalDb.tableLedgers,
      columns: ['id'],
      where: 'ownerUid = ?',
      whereArgs: [ownerUid],
    );

    if (ledgerRows.isEmpty) return [];

    final ownedIds = ledgerRows.map((r) => r['id'] as String).toList();
    final placeholders = List.filled(ownedIds.length, '?').join(',');

    final rows = await db.rawQuery('''
      SELECT *
      FROM ${LocalDb.tableExpenses}
      WHERE deleted = 0
        AND ledgerId IN ($placeholders)
        AND deleteRequestByUid IS NOT NULL
        AND deleteRequestByUid != ''
      ORDER BY deleteRequestAt DESC, updatedAt DESC
    ''', ownedIds);

    return rows.map((r) => Expense.fromMap(r)).toList();
  }

  /// Resolves the latest activity time (in UTC ms) for a ledger.
  static Future<int?> getLedgerLastActivityTime(String ledgerId) async {
    final db = await LocalDb.database;

    // Check latest expense
    final expenseRows = await db.rawQuery('''
      SELECT MAX(takenAt) as maxTaken, MAX(updatedAt) as maxUpdated
      FROM ${LocalDb.tableExpenses}
      WHERE ledgerId = ?
    ''', [ledgerId]);

    int? maxExpenseTime;
    if (expenseRows.isNotEmpty) {
      final t1 = expenseRows.first['maxTaken'] as int?;
      final t2 = expenseRows.first['maxUpdated'] as int?;
      if (t1 != null || t2 != null) {
        maxExpenseTime = ((t1 ?? 0) > (t2 ?? 0)) ? t1 : t2;
      }
    }

    // Check latest log
    final logRows = await db.rawQuery('''
      SELECT MAX(createdAt) as maxLog
      FROM ${LocalDb.tableActivityLogs}
      WHERE ledgerId = ?
    ''', [ledgerId]);

    int? maxLogTime;
    if (logRows.isNotEmpty) {
      maxLogTime = logRows.first['maxLog'] as int?;
    }

    if (maxExpenseTime == null && maxLogTime == null) return null;
    return ((maxExpenseTime ?? 0) > (maxLogTime ?? 0)) ? maxExpenseTime : maxLogTime;
  }

  /// Fetches activity logs for a ledger sorted by newest first.
  static Future<List<ActivityLog>> getActivityLogs(String ledgerId) async {
    final db = await LocalDb.database;
    final rows = await db.query(
      LocalDb.tableActivityLogs,
      where: 'ledgerId = ?',
      whereArgs: [ledgerId],
      orderBy: 'createdAt DESC',
    );
    return rows.map((r) => ActivityLog.fromMap(r)).toList();
  }
}

/// Reactive provider counting all pending delete requests across all ledgers owned by current user.
/// Drives the red badge on the Nhóm tab.
final totalOwnerPendingDeleteRequestsProvider = FutureProvider.autoDispose<int>((ref) async {
  ref.watch(expenseUpdateSignalProvider);
  ref.watch(ledgerUpdateSignalProvider);
  final user = ref.watch(authStateProvider).value;
  if (user == null) return 0;
  return LedgerQueries.countOwnerPendingDeleteRequests(user.uid);
});

/// Reactive provider for this month's total spending of a specific ledger.
final ledgerMonthTotalProvider = FutureProvider.autoDispose.family<int, String>((ref, ledgerId) async {
  ref.watch(expenseUpdateSignalProvider);
  ref.watch(ledgerUpdateSignalProvider);
  return LedgerQueries.getLedgerMonthTotal(ledgerId: ledgerId);
});

/// Reactive provider for member spending ("Ai chi bao nhiêu") of a specific ledger.
final ledgerMemberSpendingProvider = FutureProvider.autoDispose.family<List<MemberSpending>, String>((ref, ledgerId) async {
  ref.watch(expenseUpdateSignalProvider);
  ref.watch(ledgerUpdateSignalProvider);
  final userLedgers = ref.watch(userLedgersProvider).value ?? [];
  final ledger = userLedgers.where((l) => l.id == ledgerId).firstOrNull;
  return LedgerQueries.getLedgerMemberSpending(ledgerId: ledgerId, ledger: ledger);
});

/// Reactive provider for pending delete requests in a specific ledger.
final ledgerPendingRequestsProvider = FutureProvider.autoDispose.family<List<Expense>, String>((ref, ledgerId) async {
  ref.watch(expenseUpdateSignalProvider);
  ref.watch(ledgerUpdateSignalProvider);
  return LedgerQueries.getPendingRequestsForLedger(ledgerId);
});

/// Reactive provider for all pending delete requests across all ledgers owned by the current user.
final allOwnerPendingRequestsProvider = FutureProvider.autoDispose<List<Expense>>((ref) async {
  ref.watch(expenseUpdateSignalProvider);
  ref.watch(ledgerUpdateSignalProvider);
  final user = ref.watch(authStateProvider).value;
  if (user == null) return [];
  return LedgerQueries.getAllPendingRequestsForOwner(user.uid);
});

/// Reactive provider resolving the last activity time for a ledger.
final ledgerLastActivityTimeProvider = FutureProvider.autoDispose.family<int?, String>((ref, ledgerId) async {
  ref.watch(expenseUpdateSignalProvider);
  ref.watch(ledgerUpdateSignalProvider);
  return LedgerQueries.getLedgerLastActivityTime(ledgerId);
});

/// Reactive provider for activity logs of a specific ledger.
final ledgerActivityLogsProvider = FutureProvider.autoDispose.family<List<ActivityLog>, String>((ref, ledgerId) async {
  ref.watch(expenseUpdateSignalProvider);
  ref.watch(ledgerUpdateSignalProvider);
  return LedgerQueries.getActivityLogs(ledgerId);
});

