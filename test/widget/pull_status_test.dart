import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/expense_providers.dart';
import 'package:locket_note/data/expense_repository.dart';
import 'package:locket_note/data/ledger_queries.dart';
import 'package:locket_note/models/expense.dart';
import 'package:locket_note/models/ledger.dart';
import 'package:locket_note/screens/ledger_detail_screen.dart';
import 'package:locket_note/screens/sync_sheet.dart';
import 'package:locket_note/services/auth_service.dart';
import 'package:locket_note/services/sync_engine.dart';
import 'package:locket_note/theme/app_theme.dart';
import 'package:locket_note/utils/date_format.dart';

class _FakeSyncEngine extends SyncEngine {
  int forcePullResult = 3;
  int forcePullCalls = 0;

  @override
  Future<int> forcePullLedger(String ledgerId, String uid) async {
    forcePullCalls++;
    return forcePullResult;
  }
}

class _FakeExpenseRepository extends ExpenseRepository {
  @override
  Future<List<Expense>> getAllPendingOrFailedExpenses({String? uid}) async => [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime.now().toUtc();
  final lastPulled = DateTime.utc(2026, 11, 29, 3, 15);
  final expectedTime = AppDateFormat.formatTime(lastPulled.millisecondsSinceEpoch);

  final sharedLedger = Ledger(
    id: 'ledger_tro',
    name: 'Trọ',
    ownerUid: 'uid_1',
    type: 'shared',
    memberUids: ['uid_1', 'uid_2'],
    members: {
      'uid_1': LedgerMember(name: 'An', role: 'owner', joinedAt: now),
      'uid_2': LedgerMember(name: 'Bình', role: 'member', joinedAt: now),
    },
    createdAt: now,
    updatedAt: now,
    lastPulledAt: lastPulled,
  );

  testWidgets('LedgerDetailScreen shows last pull time and "Làm mới sổ này" button', (tester) async {
    final fakeEngine = _FakeSyncEngine();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => Stream.value(const AppUser(uid: 'uid_1', email: 'a@b.com'))),
          userLedgersProvider.overrideWith((ref) => Future.value([sharedLedger])),
          ledgerMonthTotalProvider(sharedLedger.id).overrideWith((ref) => Future.value(100000)),
          ledgerMemberSpendingProvider(sharedLedger.id).overrideWith((ref) => Future.value([])),
          ledgerPendingRequestsProvider(sharedLedger.id).overrideWith((ref) => Future.value([])),
          ledgerActivityLogsProvider(sharedLedger.id).overrideWith((ref) => Future.value([])),
          syncEngineProvider.overrideWithValue(fakeEngine),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          locale: const Locale('vi', 'VN'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: LedgerDetailScreen(ledgerId: sharedLedger.id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cập nhật từ máy chủ lúc $expectedTime'), findsOneWidget);
    expect(find.text('Làm mới sổ này'), findsOneWidget);

    await tester.tap(find.text('Làm mới sổ này'));
    await tester.pumpAndSettle();

    expect(fakeEngine.forcePullCalls, 1);
    expect(find.text('Đã nhận 3 tài liệu từ máy chủ'), findsWidgets);
  });

  testWidgets('SyncSheet shows per-ledger last-pull time', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => Stream.value(const AppUser(uid: 'uid_1', email: 'a@b.com'))),
          userLedgersProvider.overrideWith((ref) => Future.value([sharedLedger])),
          expenseRepositoryProvider.overrideWithValue(_FakeExpenseRepository()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          locale: const Locale('vi', 'VN'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(
            body: Material(
              color: Colors.transparent,
              child: SyncSheet(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Trọ: Cập nhật từ máy chủ lúc $expectedTime'), findsOneWidget);
  });
}

