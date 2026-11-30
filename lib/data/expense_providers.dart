import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/expense.dart';
import '../models/ledger.dart';
import '../services/auth_service.dart';
import '../services/ledger_service.dart';
import 'expense_repository.dart';
import 'local_db.dart';

/// Stream provider emitting whenever any write operation occurs on [ExpenseRepository].
final expenseUpdateSignalProvider = StreamProvider<int>((ref) async* {
  var seq = 0;
  await for (final _ in ExpenseRepository.changes) {
    yield ++seq;
  }
});

/// Stream provider emitting whenever any ledger metadata changes in [LedgerService].
final ledgerUpdateSignalProvider = StreamProvider<int>((ref) async* {
  var seq = 0;
  await for (final _ in LedgerService.changes) {
    yield ++seq;
  }
});

/// Notifier managing the currently active ledger ID.
class ActiveLedgerIdNotifier extends Notifier<String> {
  static const String _prefPrefix = 'active_ledger_id';

  @override
  String build() {
    final user = ref.watch(authStateProvider).value;
    if (user == null) return '';

    final defaultId = 'personal_${user.uid}';
    _loadPersisted(user.uid);
    return defaultId;
  }

  Future<void> _loadPersisted(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = '${_prefPrefix}_$uid';
      final saved = prefs.getString(key);
      if (saved != null && saved.isNotEmpty) {
        state = saved;
      }
    } catch (_) {}
  }

  Future<void> setLedgerId(String ledgerId) async {
    if (ledgerId == state) return;
    state = ledgerId;
    final user = ref.read(authStateProvider).value;
    if (user != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('${_prefPrefix}_${user.uid}', ledgerId);
      } catch (_) {}
    }
  }

  Future<void> resetToPersonal() async {
    final user = ref.read(authStateProvider).value;
    if (user != null) {
      await setLedgerId('personal_${user.uid}');
    }
  }
}

final activeLedgerIdProvider = NotifierProvider<ActiveLedgerIdNotifier, String>(
  ActiveLedgerIdNotifier.new,
);

/// Provider resolving the active Ledger object.
final activeLedgerProvider = FutureProvider.autoDispose<Ledger?>((ref) async {
  final activeId = ref.watch(activeLedgerIdProvider);
  final user = ref.watch(authStateProvider).value;
  if (activeId.isEmpty || user == null) return null;

  // React to repository/ledger updates
  ref.watch(expenseUpdateSignalProvider);
  ref.watch(ledgerUpdateSignalProvider);

  final db = await LocalDb.database;
  final results = await db.query(
    LocalDb.tableLedgers,
    where: 'id = ?',
    whereArgs: [activeId],
    limit: 1,
  );

  if (results.isNotEmpty) {
    return Ledger.fromMap(results.first);
  }

  if (activeId == 'personal_${user.uid}') {
    return Ledger.personal(
      uid: user.uid,
      displayName: user.displayName ?? 'Tôi',
    );
  }

  return null;
});

/// Provider listing all ledgers where the current user is owner or member.
final userLedgersProvider = FutureProvider.autoDispose<List<Ledger>>((ref) async {
  ref.watch(expenseUpdateSignalProvider);
  ref.watch(ledgerUpdateSignalProvider);
  final user = ref.watch(authStateProvider).value;
  if (user == null) return [];

  final db = await LocalDb.database;
  final rows = await db.query(LocalDb.tableLedgers, orderBy: 'createdAt ASC');
  final all = rows.map((r) => Ledger.fromMap(r)).toList();
  return all.where((l) => l.isMember(user.uid) || l.isOwner(user.uid)).toList();
});

/// Provider for pending delete requests badge (G3).
/// Returns count if current user is owner of active ledger, 0 otherwise.
final activePendingDeleteRequestsCountProvider = FutureProvider.autoDispose<int>((ref) async {
  ref.watch(expenseUpdateSignalProvider);
  ref.watch(ledgerUpdateSignalProvider);
  final activeId = ref.watch(activeLedgerIdProvider);
  final activeLedger = ref.watch(activeLedgerProvider).value;
  final user = ref.watch(authStateProvider).value;
  if (activeId.isEmpty || activeLedger == null || user == null) return 0;
  if (!activeLedger.isOwner(user.uid)) return 0;

  final repo = ref.watch(expenseRepositoryProvider);
  return repo.getPendingDeleteRequestsCount(activeId);
});

/// Reactive provider for today's non-deleted expenses. Automatically re-evaluates
/// whenever a repository write occurs (insert, update, delete, sync state change).
final todayExpensesProvider = FutureProvider.autoDispose<List<Expense>>((ref) async {
  ref.watch(expenseUpdateSignalProvider);
  ref.watch(ledgerUpdateSignalProvider);
  final repo = ref.watch(expenseRepositoryProvider);
  return repo.getExpensesForToday();
});

/// Reactive provider calculating today's total spending in VND.
final todayTotalProvider = Provider.autoDispose<int>((ref) {
  final asyncExpenses = ref.watch(todayExpensesProvider);
  final expenses = asyncExpenses.value ?? [];
  int total = 0;
  for (final exp in expenses) {
    total += exp.amountVnd;
  }
  return total;
});

/// Reactive provider tracking pending, syncing, or failed sync records count.
final pendingSyncCountProvider = FutureProvider.autoDispose<int>((ref) async {
  ref.watch(expenseUpdateSignalProvider);
  ref.watch(ledgerUpdateSignalProvider);
  final repo = ref.watch(expenseRepositoryProvider);
  return repo.getPendingSyncCount();
});

