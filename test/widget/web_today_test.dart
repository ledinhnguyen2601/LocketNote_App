import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/expense_providers.dart';
import 'package:locket_note/data/expense_repository.dart';
import 'package:locket_note/models/ledger.dart';
import 'package:locket_note/screens/today_screen.dart';
import 'package:locket_note/services/auth_service.dart';
import 'package:locket_note/theme/app_theme.dart';
import 'package:sqflite/sqflite.dart';

class _EmptyTodayDb implements Database {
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
    return [];
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) async {
    if (sql.contains('SUM(amountVnd)')) {
      return [
        {'total': 0}
      ];
    }
    return [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const uid = 'uid_web_test';
  const ledgerId = 'personal_$uid';
  final now = DateTime.now().toUtc();
  final ledger = Ledger(
    id: ledgerId,
    name: 'Cá nhân',
    ownerUid: uid,
    type: 'personal',
    memberUids: [uid],
    members: {uid: LedgerMember(name: 'Tester', role: 'owner', joinedAt: now)},
    createdAt: now,
    updatedAt: now,
  );

  Widget wrapToday({required bool isWeb}) {
    final repo = ExpenseRepository(uid: uid, ledgerId: ledgerId, mockDb: _EmptyTodayDb());
    return ProviderScope(
      overrides: [
        authStateProvider.overrideWith(
          (ref) => Stream.value(const AppUser(uid: uid, email: 't@example.com', displayName: 'Tester')),
        ),
        expenseRepositoryProvider.overrideWithValue(repo),
        activeLedgerProvider.overrideWith((ref) => Future.value(ledger)),
        userLedgersProvider.overrideWith((ref) => Future.value([ledger])),
        activePendingDeleteRequestsCountProvider.overrideWith((ref) => Future.value(0)),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: TodayScreen(isWebOverride: isWeb),
      ),
    );
  }

  testWidgets('TodayScreen hides mobile-only ML Kit utility tiles when kIsWeb is true', (tester) async {
    await tester.pumpWidget(wrapToday(isWeb: true));
    await tester.pumpAndSettle();

    expect(find.text('Tổng chi hôm nay'), findsOneWidget);
    expect(find.text('Quét tính số'), findsNothing);
    expect(find.text('Quét QR hàng'), findsNothing);
  });

  testWidgets('TodayScreen preserves ML Kit utility tiles on Android (isWeb=false)', (tester) async {
    await tester.pumpWidget(wrapToday(isWeb: false));
    await tester.pumpAndSettle();

    expect(find.text('Tổng chi hôm nay'), findsOneWidget);
    expect(find.text('Quét tính số'), findsOneWidget);
    expect(find.text('Quét QR hàng'), findsOneWidget);
  });
}
