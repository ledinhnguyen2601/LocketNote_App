import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/expense.dart';
import 'expense_repository.dart';

/// Stream provider emitting whenever any write operation occurs on [ExpenseRepository].
final expenseUpdateSignalProvider = StreamProvider<void>((ref) {
  return ExpenseRepository.changes;
});

/// Reactive provider for today's non-deleted expenses. Automatically re-evaluates
/// whenever a repository write occurs (insert, update, delete, sync state change).
final todayExpensesProvider = FutureProvider.autoDispose<List<Expense>>((ref) async {
  ref.watch(expenseUpdateSignalProvider);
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
  final repo = ref.watch(expenseRepositoryProvider);
  return repo.getPendingSyncCount();
});

