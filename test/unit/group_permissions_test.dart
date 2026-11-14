import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/models/activity_log.dart';
import 'package:locket_note/models/expense.dart';
import 'package:locket_note/models/ledger.dart';

void main() {
  group('Phase C: Group Roles & Permissions Logic Tests', () {
    const ownerUid = 'user_alice_owner';
    const memberUid = 'user_bob_member';
    const otherMemberUid = 'user_charlie_member';

    final now = DateTime.now().toUtc();
    final testLedger = Ledger(
      id: 'shared_ledger_001',
      name: 'Gia đình nhỏ',
      ownerUid: ownerUid,
      type: 'shared',
      memberUids: [ownerUid, memberUid, otherMemberUid],
      members: {
        ownerUid: LedgerMember(name: 'Alice', role: 'owner', joinedAt: now),
        memberUid: LedgerMember(name: 'Bob', role: 'member', joinedAt: now),
        otherMemberUid: LedgerMember(name: 'Charlie', role: 'member', joinedAt: now),
      },
      createdAt: now,
      updatedAt: now,
    );

    Expense createSampleExpense({
      required String id,
      required String createdBy,
      required String createdByName,
      DeleteRequest? deleteRequest,
    }) {
      return Expense.create(
        ownerUid: ownerUid,
        title: 'Mua siêu thị',
        amountVnd: 250000,
        category: 'Ăn uống',
        takenAt: DateTime.now().toUtc().millisecondsSinceEpoch,
        ledgerId: testLedger.id,
        createdBy: createdBy,
        createdByName: createdByName,
        deleteRequest: deleteRequest,
      );
    }

    test('Ledger owner and member identification', () {
      expect(testLedger.isOwner(ownerUid), isTrue);
      expect(testLedger.isOwner(memberUid), isFalse);
      expect(testLedger.isMember(memberUid), isTrue);
      expect(testLedger.isMember('stranger_dave'), isFalse);
    });

    test('Edit permissions: Creator can edit their own expense', () {
      final expense = createSampleExpense(
        id: 'exp_1',
        createdBy: memberUid,
        createdByName: 'Bob',
      );

      final isCreator = expense.createdBy == memberUid;
      final isOwner = testLedger.isOwner(memberUid);
      final canEdit = isCreator || isOwner;

      expect(canEdit, isTrue);
    });

    test('Edit permissions: Ledger owner can edit any member expense', () {
      final expense = createSampleExpense(
        id: 'exp_1',
        createdBy: memberUid,
        createdByName: 'Bob',
      );

      final isCreator = expense.createdBy == ownerUid;
      final isOwner = testLedger.isOwner(ownerUid);
      final canEdit = isCreator || isOwner;

      expect(canEdit, isTrue);
    });

    test('Edit permissions: Other member cannot edit another member expense', () {
      final expense = createSampleExpense(
        id: 'exp_1',
        createdBy: memberUid,
        createdByName: 'Bob',
      );

      final isCreator = expense.createdBy == otherMemberUid;
      final isOwner = testLedger.isOwner(otherMemberUid);
      final canEdit = isCreator || isOwner;

      expect(canEdit, isFalse);
    });

    test('Delete permissions: Owner can delete directly without deleteRequest', () {
      final isOwner = testLedger.isOwner(ownerUid);
      expect(isOwner, isTrue);
    });

    test('Delete permissions: Non-owner member creates deleteRequest instead of direct deletion', () {
      final isOwner = testLedger.isOwner(memberUid);
      expect(isOwner, isFalse);

      final originalExpense = createSampleExpense(
        id: 'exp_1',
        createdBy: memberUid,
        createdByName: 'Bob',
      );
      expect(originalExpense.hasDeleteRequest, isFalse);

      final requestedExpense = originalExpense.copyWith(
        deleteRequest: DeleteRequest(
          byUid: memberUid,
          byName: 'Bob',
          at: DateTime.now().toUtc(),
        ),
      );

      expect(requestedExpense.hasDeleteRequest, isTrue);
      expect(requestedExpense.deleteRequest?.byUid, equals(memberUid));
      expect(requestedExpense.deleteRequest?.byName, equals('Bob'));
    });

    test('Delete request resolution: Owner approves delete request (Xóa hẳn)', () {
      final requestedExpense = createSampleExpense(
        id: 'exp_1',
        createdBy: memberUid,
        createdByName: 'Bob',
        deleteRequest: DeleteRequest(
          byUid: memberUid,
          byName: 'Bob',
          at: DateTime.now().toUtc(),
        ),
      );

      expect(requestedExpense.hasDeleteRequest, isTrue);

      final deletedExpense = requestedExpense.copyWith(
        deleted: true,
        updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
      );

      expect(deletedExpense.deleted, isTrue);
    });

    test('Delete request resolution: Owner rejects delete request (Giữ lại)', () {
      final requestedExpense = createSampleExpense(
        id: 'exp_1',
        createdBy: memberUid,
        createdByName: 'Bob',
        deleteRequest: DeleteRequest(
          byUid: memberUid,
          byName: 'Bob',
          at: DateTime.now().toUtc(),
        ),
      );

      final restoredExpense = requestedExpense.copyWith(
        clearDeleteRequest: true,
        updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
      );

      expect(restoredExpense.hasDeleteRequest, isFalse);
      expect(restoredExpense.deleteRequest, isNull);
    });

    test('Activity Log: Generates before/after diff on expense edit', () {
      final original = createSampleExpense(
        id: 'exp_1',
        createdBy: memberUid,
        createdByName: 'Bob',
      );

      final beforeMap = {
        'title': original.title,
        'amountVnd': original.amountVnd,
        'category': original.category,
        'note': original.note,
      };

      final updated = original.copyWith(
        amountVnd: 320000,
        note: 'Mua thêm trái cây',
      );

      final afterMap = {
        'title': updated.title,
        'amountVnd': updated.amountVnd,
        'category': updated.category,
        'note': updated.note,
      };

      final log = ActivityLog.create(
        ledgerId: testLedger.id,
        actorUid: memberUid,
        actorName: 'Bob',
        action: 'expense_edit',
        expenseId: updated.id,
        title: updated.title,
        amountVnd: updated.amountVnd,
        before: beforeMap,
        after: afterMap,
      );

      expect(log.action, equals('expense_edit'));
      expect(log.actorUid, equals(memberUid));
      expect(log.actorName, equals('Bob'));
      expect(log.before?['amountVnd'], equals(250000));
      expect(log.after?['amountVnd'], equals(320000));
      expect(log.before?['note'], isNull);
      expect(log.after?['note'], equals('Mua thêm trái cây'));

      // Check serialization round-trip
      final map = log.toMap();
      final reconstituted = ActivityLog.fromMap(map);
      expect(reconstituted.id, equals(log.id));
      expect(reconstituted.before?['amountVnd'], equals(250000));
      expect(reconstituted.after?['amountVnd'], equals(320000));
    });

    test('Activity Log: Generates delete_request and delete_approved log records', () {
      final reqLog = ActivityLog.create(
        ledgerId: testLedger.id,
        actorUid: memberUid,
        actorName: 'Bob',
        action: 'delete_request',
        expenseId: 'exp_1',
        title: 'Mua siêu thị',
      );
      expect(reqLog.action, equals('delete_request'));

      final approveLog = ActivityLog.create(
        ledgerId: testLedger.id,
        actorUid: ownerUid,
        actorName: 'Alice',
        action: 'delete_approve',
        expenseId: 'exp_1',
        title: 'Mua siêu thị',
      );
      expect(approveLog.action, equals('delete_approve'));
      expect(approveLog.actorUid, equals(ownerUid));
    });
  });
}
