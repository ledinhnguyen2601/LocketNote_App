import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/expense_providers.dart';
import 'package:locket_note/data/ledger_queries.dart';
import 'package:locket_note/models/expense.dart';
import 'package:locket_note/models/ledger.dart';
import 'package:locket_note/screens/ledger_detail_screen.dart';
import 'package:locket_note/screens/ledgers_screen.dart';
import 'package:locket_note/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime.now().toUtc();
  const ownerUid = 'owner_001';
  const memberUid = 'member_002';

  final sharedLedger = Ledger(
    id: 'ledger_shared_test',
    name: 'Sổ Chi Tiêu Nhóm Trọ',
    ownerUid: ownerUid,
    type: 'shared',
    memberUids: [ownerUid, memberUid],
    members: {
      ownerUid: LedgerMember(name: 'Trưởng Phòng', role: 'owner', joinedAt: now),
      memberUid: LedgerMember(name: 'Thành Viên A', role: 'member', joinedAt: now),
    },
    createdAt: now,
    updatedAt: now,
  );

  final testPendingExpense = Expense(
    id: 'exp_pending_1',
    title: 'Đi chợ mua rau',
    amountVnd: 50000,
    takenAt: now.millisecondsSinceEpoch,
    ledgerId: sharedLedger.id,
    createdBy: memberUid,
    createdByName: 'Thành Viên A',
    deleteRequest: DeleteRequest(
      byUid: memberUid,
      byName: 'Thành Viên A',
      at: now,
    ),
    createdAt: now.millisecondsSinceEpoch,
    updatedAt: now.millisecondsSinceEpoch,
  );

  Widget buildDetailScreen({
    required String currentUid,
    required Ledger ledger,
    int initialTab = 0,
    List<Expense> pendingExpenses = const [],
  }) {
    return ProviderScope(
      overrides: [
        authStateProvider.overrideWith((ref) => Stream.value(AppUser(uid: currentUid, email: 'test@mail.com'))),
        userLedgersProvider.overrideWith((ref) => Future.value([ledger])),
        ledgerPendingRequestsProvider(ledger.id).overrideWith((ref) => Future.value(pendingExpenses)),
        ledgerMonthTotalProvider(ledger.id).overrideWith((ref) => Future.value(250000)),
        ledgerMemberSpendingProvider(ledger.id).overrideWith(
          (ref) => Future.value([
            const MemberSpending(uid: ownerUid, name: 'Trưởng Phòng', totalVnd: 150000, percentage: 60.0),
            const MemberSpending(uid: memberUid, name: 'Thành Viên A', totalVnd: 100000, percentage: 40.0),
          ]),
        ),
        ledgerActivityLogsProvider(ledger.id).overrideWith((ref) => Future.value([])),
      ],
      child: MaterialApp(
        locale: const Locale('vi', 'VN'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: LedgerDetailScreen(
          ledgerId: ledger.id,
          initialTabIndex: initialTab,
        ),
      ),
    );
  }

  group('G12.5 Ledger Detail Screen - Role-Based Visibility', () {
    testWidgets('Owner sees "Mời" tab, "Xóa hẳn", "Giữ lại" and does NOT see "Rời sổ"', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        buildDetailScreen(
          currentUid: ownerUid,
          ledger: sharedLedger,
          initialTab: 0,
          pendingExpenses: [testPendingExpense],
        ),
      );
      await tester.pumpAndSettle();

      // Owner sees all 5 tabs including "Mời" (G12.5 §5)
      expect(find.text('Tổng quan'), findsOneWidget);
      expect(find.text('Thành viên'), findsOneWidget);
      expect(find.text('Yêu cầu xóa'), findsOneWidget);
      expect(find.text('Lịch sử'), findsOneWidget);
      expect(find.text('Mời'), findsOneWidget);

      // Tab 1: "Xem sổ này" and "Ai chi bao nhiêu" exist (G12.5 §1)
      expect(find.text('Xem sổ này'), findsOneWidget);
      expect(find.text('Ai chi bao nhiêu'), findsOneWidget);
      expect(find.text('Trưởng Phòng'), findsOneWidget);
      expect(find.text('Thành Viên A'), findsOneWidget);

      // Switch to Tab 2 (Thành viên)
      await tester.tap(find.text('Thành viên'));
      await tester.pumpAndSettle();

      // Owner does NOT see "Rời sổ" (must transfer first)
      expect(find.text('Rời sổ'), findsNothing);

      // Owner sees member management options on other members
      expect(find.byType(PopupMenuButton<String>), findsOneWidget);

      // Switch to Tab 3 (Yêu cầu xóa)
      await tester.tap(find.text('Yêu cầu xóa'));
      await tester.pumpAndSettle();

      // Owner sees "Xóa hẳn" and "Giữ lại" (G12.5 §3)
      expect(find.text('Xóa hẳn'), findsOneWidget);
      expect(find.text('Giữ lại'), findsOneWidget);
      expect(find.text('Hủy yêu cầu'), findsNothing);
    });

    testWidgets('Member does NOT see "Mời" tab, sees "Rời sổ", and sees only own requests with "Hủy yêu cầu"', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        buildDetailScreen(
          currentUid: memberUid,
          ledger: sharedLedger,
          initialTab: 0,
          pendingExpenses: [testPendingExpense],
        ),
      );
      await tester.pumpAndSettle();

      // Member sees 4 tabs, "Mời" tab is HIDDEN (G12.5 §5)
      expect(find.text('Tổng quan'), findsOneWidget);
      expect(find.text('Thành viên'), findsOneWidget);
      expect(find.text('Yêu cầu xóa'), findsOneWidget);
      expect(find.text('Lịch sử'), findsOneWidget);
      expect(find.text('Mời'), findsNothing);

      // Switch to Tab 2 (Thành viên)
      await tester.tap(find.text('Thành viên'));
      await tester.pumpAndSettle();

      // Member sees "Rời sổ" (G12.5 §2)
      expect(find.text('Rời sổ'), findsOneWidget);
      // Member does NOT see owner actions ("Mời ra khỏi sổ", "Chuyển quyền trưởng")
      expect(find.byType(PopupMenuButton<String>), findsNothing);

      // Switch to Tab 3 (Yêu cầu xóa)
      await tester.tap(find.text('Yêu cầu xóa'));
      await tester.pumpAndSettle();

      // Member sees own request with "Hủy yêu cầu", NOT "Xóa hẳn" or "Giữ lại" (G12.5 §3)
      expect(find.text('Hủy yêu cầu'), findsOneWidget);
      expect(find.text('Xóa hẳn'), findsNothing);
      expect(find.text('Giữ lại'), findsNothing);
    });
  });

  group('G12.4 LedgersScreen Personal Ledger Label Tests', () {
    testWidgets('personal ledger card shows "Cá nhân" and has NO role label', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final personalLedger = Ledger.personal(uid: 'user_xyz', displayName: 'Tôi');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateProvider.overrideWith((ref) => Stream.value(const AppUser(uid: 'user_xyz', email: 'xyz@mail.com'))),
            userLedgersProvider.overrideWith((ref) => Future.value([personalLedger])),
            totalOwnerPendingDeleteRequestsProvider.overrideWith((ref) => Future.value(0)),
            ledgerMonthTotalProvider(personalLedger.id).overrideWith((ref) => Future.value(0)),
            ledgerPendingRequestsProvider(personalLedger.id).overrideWith((ref) => Future.value([])),
            ledgerLastActivityTimeProvider(personalLedger.id).overrideWith((ref) => Future.value(null)),
          ],
          child: const MaterialApp(
            locale: Locale('vi', 'VN'),
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: LedgersScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Title & buttons
      expect(find.text('Nhóm & sổ chi tiêu'), findsOneWidget);
      expect(find.text('Tạo sổ mới'), findsOneWidget);
      expect(find.text('Nhập mã mời'), findsWidgets);

      // Personal ledger card shows "Cá nhân"
      expect(find.text('Cá nhân'), findsWidgets);

      // Personal ledger card has NO role label ("Trưởng sổ" or "Thành viên" must NOT exist)
      expect(find.text('Trưởng sổ'), findsNothing);
      expect(find.text('Thành viên'), findsNothing);

      // Empty state for shared ledgers exists
      expect(find.text('Tạo nhóm trọ'), findsOneWidget);
    });
  });
}

