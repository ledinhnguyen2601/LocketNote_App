import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/models/expense.dart';
import 'package:locket_note/services/sync_engine.dart';

void main() {
  group('Phase C: G7 Merge Rules & MergeEngine Tests', () {
    const ownerUid = 'user_alice';
    const ledgerId = 'shared_ledger_001';

    Expense createExpense({
      required String id,
      required int amountVnd,
      required int updatedAt,
      bool deleted = false,
      DeleteRequest? deleteRequest,
    }) {
      return Expense(
        id: id,
        ownerUid: ownerUid,
        title: 'Cà phê sáng',
        amountVnd: amountVnd,
        category: 'Ăn uống',
        takenAt: 1700000000000,
        syncStatus: 'synced',
        retryCount: 0,
        deleted: deleted,
        createdAt: 1700000000000,
        updatedAt: updatedAt,
        ledgerId: ledgerId,
        createdBy: ownerUid,
        createdByName: 'Alice',
        deleteRequest: deleteRequest,
      );
    }

    test('Scenario 1: Incoming record does not exist locally', () {
      final incoming = createExpense(id: 'exp_new', amountVnd: 45000, updatedAt: 1700000010000);
      final outcome = MergeEngine.evaluate(local: null, incoming: incoming);
      expect(outcome, equals(MergeOutcome.applyIncoming));

      // If incoming is already deleted and no local record exists, no-op (keepLocal)
      final incomingDeleted = incoming.copyWith(deleted: true);
      final outcomeDeleted = MergeEngine.evaluate(local: null, incoming: incomingDeleted);
      expect(outcomeDeleted, equals(MergeOutcome.keepLocal));
    });

    test('Scenario 2: Authoritative real delete in incoming wins over local changes', () {
      final local = createExpense(
        id: 'exp_1',
        amountVnd: 50000,
        updatedAt: 1700000020000, // Newer local timestamp
        deleted: false,
      );

      final incomingDeleted = createExpense(
        id: 'exp_1',
        amountVnd: 45000,
        updatedAt: 1700000010000, // Older incoming timestamp
        deleted: true,
      );

      final outcome = MergeEngine.evaluate(local: local, incoming: incomingDeleted);
      expect(outcome, equals(MergeOutcome.deleteLocal));
    });

    test('Scenario 3: Incoming deleteRequest is authoritative over normal local updates', () {
      final local = createExpense(
        id: 'exp_2',
        amountVnd: 60000,
        updatedAt: 1700000030000, // Local was edited
        deleteRequest: null,
      );

      final incomingWithDeleteReq = createExpense(
        id: 'exp_2',
        amountVnd: 55000,
        updatedAt: 1700000020000, // Older incoming
        deleteRequest: DeleteRequest(
          byUid: 'user_bob',
          byName: 'Bob',
          at: DateTime.fromMillisecondsSinceEpoch(1700000020000, isUtc: true),
        ),
      );

      final outcome = MergeEngine.evaluate(local: local, incoming: incomingWithDeleteReq);
      expect(outcome, equals(MergeOutcome.applyIncoming));
    });

    test('Scenario 4: Local deleteRequest vs Incoming cleared request', () {
      final localWithDeleteReq = createExpense(
        id: 'exp_3',
        amountVnd: 70000,
        updatedAt: 1700000010000,
        deleteRequest: DeleteRequest(
          byUid: 'user_bob',
          byName: 'Bob',
          at: DateTime.fromMillisecondsSinceEpoch(1700000010000, isUtc: true),
        ),
      );

      // Cloud owner resolved request (cleared deleteRequest) with newer timestamp
      final incomingResolved = createExpense(
        id: 'exp_3',
        amountVnd: 70000,
        updatedAt: 1700000020000, // Newer cloud timestamp
        deleteRequest: null,
      );

      final outcomeResolved = MergeEngine.evaluate(
        local: localWithDeleteReq,
        incoming: incomingResolved,
      );
      expect(outcomeResolved, equals(MergeOutcome.applyIncoming));

      // Conversely, if local deleteRequest is NEWER than incoming state without request, keep local
      final localNewerDeleteReq = localWithDeleteReq.copyWith(updatedAt: 1700000030000);
      final outcomeKeepLocal = MergeEngine.evaluate(
        local: localNewerDeleteReq,
        incoming: incomingResolved,
      );
      expect(outcomeKeepLocal, equals(MergeOutcome.keepLocal));
    });

    test('Scenario 5: Last-Write-Wins (LWW) by updatedAt for standard edits', () {
      final localOlder = createExpense(
        id: 'exp_4',
        amountVnd: 80000,
        updatedAt: 1700000010000,
      );

      final incomingNewer = createExpense(
        id: 'exp_4',
        amountVnd: 85000,
        updatedAt: 1700000020000,
      );

      // Newer incoming wins
      expect(
        MergeEngine.evaluate(local: localOlder, incoming: incomingNewer),
        equals(MergeOutcome.applyIncoming),
      );

      // Older incoming is rejected in favor of newer local
      final incomingOlder = incomingNewer.copyWith(updatedAt: 1700000005000);
      expect(
        MergeEngine.evaluate(local: localOlder, incoming: incomingOlder),
        equals(MergeOutcome.keepLocal),
      );

      // Equal timestamps: incoming applied for deterministic convergence
      final incomingEqual = incomingNewer.copyWith(updatedAt: localOlder.updatedAt);
      expect(
        MergeEngine.evaluate(local: localOlder, incoming: incomingEqual),
        equals(MergeOutcome.applyIncoming),
      );
    });
  });
}
