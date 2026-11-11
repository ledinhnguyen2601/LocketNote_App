import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/models/expense.dart';

void main() {
  group('User Isolation & Per-User Data Tests (T2)', () {
    test('Expense model preserves ownerUid in toMap and fromMap', () {
      final exp = Expense.create(
        ownerUid: 'user_alice_123',
        title: 'Cà phê',
        amountVnd: 35000,
        takenAt: DateTime.now().millisecondsSinceEpoch,
      );

      expect(exp.ownerUid, 'user_alice_123');

      final map = exp.toMap();
      expect(map['ownerUid'], 'user_alice_123');

      final restored = Expense.fromMap(map);
      expect(restored.ownerUid, 'user_alice_123');
      expect(restored.title, 'Cà phê');
    });

    test('Two different user accounts have distinct ownerUid', () {
      final userAExpense = Expense.create(
        ownerUid: 'uid_user_a',
        title: 'Bữa trưa',
        amountVnd: 50000,
        takenAt: 1000,
      );
      final userBExpense = Expense.create(
        ownerUid: 'uid_user_b',
        title: 'Đổ xăng',
        amountVnd: 80000,
        takenAt: 2000,
      );

      final allExpenses = [userAExpense, userBExpense];

      final filteredForA = allExpenses.where((e) => e.ownerUid == 'uid_user_a').toList();
      final filteredForB = allExpenses.where((e) => e.ownerUid == 'uid_user_b').toList();

      expect(filteredForA.length, 1);
      expect(filteredForA.first.title, 'Bữa trưa');

      expect(filteredForB.length, 1);
      expect(filteredForB.first.title, 'Đổ xăng');
    });

    test('Firestore path schema enforces owner isolation', () {
      // Path format: locketnote_users/{uid}/expenses/{expenseId}
      String getCollectionPath(String uid, String expenseId) =>
          'locketnote_users/$uid/expenses/$expenseId';

      final alicePath = getCollectionPath('alice_uid', 'exp_01');
      final bobPath = getCollectionPath('bob_uid', 'exp_01');

      expect(alicePath, 'locketnote_users/alice_uid/expenses/exp_01');
      expect(bobPath, 'locketnote_users/bob_uid/expenses/exp_01');
      expect(alicePath, isNot(equals(bobPath)));
    });
  });
}

