import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/expense_providers.dart';
import 'package:locket_note/models/ledger.dart';
import 'package:locket_note/screens/add_expense_screen.dart';
import 'package:locket_note/services/auth_service.dart';
import 'package:locket_note/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime.now().toUtc();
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
  );

  testWidgets('AddExpenseScreen displays "Ghi vào: Trọ" and opens LedgerPickerSheet on tap', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => Stream.value(const AppUser(uid: 'uid_1', email: 'a@b.com'))),
          activeLedgerProvider.overrideWith((ref) => Future.value(sharedLedger)),
          userLedgersProvider.overrideWith((ref) => Future.value([sharedLedger])),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          locale: const Locale('vi', 'VN'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: AddExpenseScreen(
            rawImagePath: '',
            takenAtUtcMs: now.millisecondsSinceEpoch - 60000,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ghi vào: Trọ'), findsOneWidget);
    expect(find.text('Đổi'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add_expense_target_ledger_selector')));
    await tester.pumpAndSettle();

    expect(find.text('Chọn sổ chi tiêu'), findsOneWidget);
  });
}

