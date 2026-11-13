import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/expense_repository.dart';
import 'package:locket_note/models/expense.dart';
import 'package:locket_note/screens/today_screen.dart';
import 'package:locket_note/widgets/expense_tile.dart';
import 'package:locket_note/widgets/glass_card.dart';
import 'package:locket_note/widgets/sync_badge.dart';

class FakeExpenseRepository extends ExpenseRepository {
  final List<Expense> _items = [];

  FakeExpenseRepository({super.uid});

  @override
  Future<List<Expense>> getExpensesForToday({String? uid}) async {
    return _items.where((e) => !e.deleted).toList();
  }

  @override
  Future<void> insert(Expense expense) async {
    _items.removeWhere((e) => e.id == expense.id);
    _items.add(expense);
    ExpenseRepository.notifyChanged();
  }

  @override
  Future<void> markSynced(
    String id, {
    String? imageUrl,
    String? imageDeleteUrl,
    String? thumbUrl,
  }) async {
    final idx = _items.indexWhere((e) => e.id == id);
    if (idx != -1) {
      _items[idx] = _items[idx].copyWith(
        syncStatus: 'synced',
        imageUrl: imageUrl,
        thumbUrl: thumbUrl,
        imageDeleteUrl: imageDeleteUrl,
        lastError: null,
      );
      ExpenseRepository.notifyChanged();
    }
  }

  @override
  Future<int> getPendingSyncCount({String? uid}) async {
    return _items.where((e) => e.syncStatus == 'pending' || e.syncStatus == 'failed').length;
  }
}

void main() {
  Widget buildTestApp(FakeExpenseRepository fakeRepo) {
    return ProviderScope(
      overrides: [
        expenseRepositoryProvider.overrideWithValue(fakeRepo),
      ],
      child: const MaterialApp(
        locale: Locale('vi', 'VN'),
        localizationsDelegates: [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: [
          Locale('vi', 'VN'),
          Locale('en', 'US'),
        ],
        home: TodayScreen(),
      ),
    );
  }

  testWidgets('Task B1: Today list and total auto-update when repository writes without manual refresh',
      (tester) async {
    final fakeRepo = FakeExpenseRepository();

    await tester.pumpWidget(buildTestApp(fakeRepo));
    await tester.pumpAndSettle();

    // Initial state: empty
    expect(find.text('Hôm nay chưa có khoản chi nào'), findsOneWidget);
    expect(find.text('0 ₫'), findsOneWidget);

    // Save a record through the repository
    final expense = Expense.create(
      title: 'Cà phê Highland',
      amountVnd: 55000,
      category: 'Ăn uống',
      takenAt: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
    await fakeRepo.insert(expense);

    // Let the reactive stream signal process
    await tester.pumpAndSettle();

    // Verify Today list and total changed automatically
    expect(find.text('Cà phê Highland'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(GlassCard), matching: find.text('55.000 ₫')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(ExpenseTile), matching: find.text('55.000 ₫')),
      findsOneWidget,
    );
    expect(find.text('55.000 ₫'), findsNWidgets(2));
    expect(find.text('Hôm nay chưa có khoản chi nào'), findsNothing);
  });

  testWidgets('Task B1: Badge flips from pending to synced automatically when record status changes',
      (tester) async {
    final fakeRepo = FakeExpenseRepository();
    final expense = Expense.create(
      title: 'Bánh mì thịt',
      amountVnd: 25000,
      category: 'Ăn uống',
      takenAt: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
    await fakeRepo.insert(expense);

    await tester.pumpWidget(buildTestApp(fakeRepo));
    await tester.pumpAndSettle();

    // Initial state: pending sync badge
    expect(find.text('Bánh mì thịt'), findsOneWidget);
    expect(find.byIcon(Icons.access_time_rounded), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_rounded), findsNothing);
    expect(tester.widget<SyncBadge>(find.byType(SyncBadge)).state, SyncBadgeState.pending);

    // Flip record to synced
    await fakeRepo.markSynced(
      expense.id,
      imageUrl: 'https://i.ibb.co/test/photo.jpg',
      thumbUrl: 'https://i.ibb.co/test/thumb.jpg',
    );

    // Let the reactive stream signal process
    await tester.pumpAndSettle();

    // Verify badge flipped to synced automatically without manual refresh
    expect(find.byIcon(Icons.cloud_done_rounded), findsOneWidget);
    expect(find.byIcon(Icons.access_time_rounded), findsNothing);
    expect(tester.widget<SyncBadge>(find.byType(SyncBadge)).state, SyncBadgeState.synced);
  });
}
