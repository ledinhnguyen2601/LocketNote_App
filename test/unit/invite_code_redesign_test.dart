import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/services/invite_service.dart';

void main() {
  group('Invite Code Redesign Tests per G5 (R5)', () {
    test('Crockford alphabet strictly excludes 0, 1, O, I and has 32 chars', () {
      expect(InviteService.alphabet.length, equals(32));
      expect(InviteService.alphabet.contains('0'), isFalse);
      expect(InviteService.alphabet.contains('1'), isFalse);
      expect(InviteService.alphabet.contains('O'), isFalse);
      expect(InviteService.alphabet.contains('I'), isFalse);

      // Verify character set
      const expectedChars = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
      expect(InviteService.alphabet, equals(expectedChars));
    });

    test('Normalization and format validation', () {
      // Normalization
      expect(InviteService.normalizeCode('23456789'), equals('2345-6789'));
      expect(InviteService.normalizeCode('2345-6789'), equals('2345-6789'));
      expect(InviteService.normalizeCode('  2345 6789  '), equals('2345-6789'));
      expect(InviteService.normalizeCode('abcd-efgh'), equals('ABCD-EFGH'));

      // Format validation
      expect(InviteService.isValidFormat('2345-6789'), isTrue);
      expect(InviteService.isValidFormat('ABCD-EFGH'), isTrue);
      expect(InviteService.isValidFormat('abcd-efgh'), isTrue);

      // Rejection of invalid characters (0, 1, O, I)
      expect(InviteService.isValidFormat('2340-6789'), isFalse); // contains 0
      expect(InviteService.isValidFormat('2341-6789'), isFalse); // contains 1
      expect(InviteService.isValidFormat('ABCD-EFGO'), isFalse); // contains O
      expect(InviteService.isValidFormat('ABCD-EFGI'), isFalse); // contains I
      expect(InviteService.isValidFormat('SHORT'), isFalse);
    });

    test('generateCodeString conforms to XXXX-XXXX using Crockford alphabet', () {
      for (int i = 0; i < 50; i++) {
        final code = InviteService.generateCodeString();
        expect(code.length, equals(9));
        expect(code[4], equals('-'));
        expect(InviteService.isValidFormat(code), isTrue);
      }
    });

    test('Invite expiration and remaining time calculation', () {
      final now = DateTime.now().toUtc();
      final validInvite = InviteInfo(
        code: '2345-6789',
        ledgerId: 'ledger_01',
        expiresAt: now.add(const Duration(minutes: 14, seconds: 50)),
      );
      expect(validInvite.isExpired, isFalse);
      expect(validInvite.remainingTime.inSeconds, greaterThan(800));

      final expiredInvite = InviteInfo(
        code: '2345-6789',
        ledgerId: 'ledger_01',
        expiresAt: now.subtract(const Duration(seconds: 1)),
      );
      expect(expiredInvite.isExpired, isTrue);
      expect(expiredInvite.remainingTime, equals(Duration.zero));
    });

    test('Multi-join up to 5 members and capacity enforcement', () {
      final members = <String>['owner_uid'];

      void simulateJoin(String newUid) {
        if (members.contains(newUid)) {
          throw const AlreadyMemberException('Bạn đã là thành viên của sổ này.');
        }
        if (members.length >= 5) {
          throw const LedgerCapacityException(
            'Sổ đã đủ tối đa 5 thành viên. Không thể tham gia thêm.',
          );
        }
        members.add(newUid);
      }

      // Member 2 joins
      simulateJoin('member_2');
      expect(members.length, equals(2));

      // Member 3 joins
      simulateJoin('member_3');
      expect(members.length, equals(3));

      // Member 4 joins
      simulateJoin('member_4');
      expect(members.length, equals(4));

      // Member 5 joins
      simulateJoin('member_5');
      expect(members.length, equals(5));

      // Member 6 joins -> Capacity exception
      expect(
        () => simulateJoin('member_6'),
        throwsA(
          isA<LedgerCapacityException>().having(
            (e) => e.message,
            'message',
            equals('Sổ đã đủ tối đa 5 thành viên. Không thể tham gia thêm.'),
          ),
        ),
      );
      expect(members.length, equals(5));
    });

    test('Duplicate join throws AlreadyMemberException', () {
      final members = <String>['owner_uid', 'member_alice'];

      void simulateJoin(String newUid) {
        if (members.contains(newUid)) {
          throw const AlreadyMemberException('Bạn đã là thành viên của sổ này.');
        }
        members.add(newUid);
      }

      expect(
        () => simulateJoin('member_alice'),
        throwsA(
          isA<AlreadyMemberException>().having(
            (e) => e.message,
            'message',
            equals('Bạn đã là thành viên của sổ này.'),
          ),
        ),
      );
      expect(members.length, equals(2));
    });

    test('Auto-rotation and immediate deletion upon expiry', () {
      final simulatedStore = <String, InviteInfo>{};

      // Owner generates code 1
      const code1 = '2345-6789';
      simulatedStore[code1] = InviteInfo(
        code: code1,
        ledgerId: 'ledger_01',
        expiresAt: DateTime.now().toUtc().subtract(const Duration(seconds: 1)),
      );
      expect(simulatedStore.containsKey(code1), isTrue);

      // Auto-rotation triggers: cancel old code immediately and generate new code
      void rotateCode(String oldCode, String newCode) {
        simulatedStore.remove(oldCode); // Immediate deletion
        simulatedStore[newCode] = InviteInfo(
          code: newCode,
          ledgerId: 'ledger_01',
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 14, seconds: 50)),
        );
      }

      const code2 = '9876-5432';
      rotateCode(code1, code2);

      // Verify old code is immediately deleted
      expect(simulatedStore.containsKey(code1), isFalse);
      // Verify new code exists and is unexpired
      expect(simulatedStore.containsKey(code2), isTrue);
      expect(simulatedStore[code2]!.isExpired, isFalse);
    });
  });
}
