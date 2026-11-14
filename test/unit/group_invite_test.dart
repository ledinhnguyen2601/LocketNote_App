import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/services/invite_service.dart';

void main() {
  group('InviteService — Crockford Base32 Alphabet', () {
    test('alphabet contains exactly 32 characters', () {
      expect(InviteService.alphabet.length, 32);
    });

    test('alphabet matches the canonical Crockford specification', () {
      expect(InviteService.alphabet, '23456789ABCDEFGHJKLMNPQRSTUVWXYZ');
    });

    test('alphabet strictly excludes confusable characters 0, 1, O, I', () {
      expect(InviteService.alphabet.contains('0'), isFalse);
      expect(InviteService.alphabet.contains('1'), isFalse);
      expect(InviteService.alphabet.contains('O'), isFalse);
      expect(InviteService.alphabet.contains('I'), isFalse);
      expect(InviteService.alphabet.contains('o'), isFalse);
      expect(InviteService.alphabet.contains('i'), isFalse);
      expect(InviteService.alphabet.contains('l'), isFalse);
    });

    test('alphabet has no duplicate characters', () {
      final unique = Set<String>.from(InviteService.alphabet.split(''));
      expect(unique.length, 32);
    });
  });

  group('InviteService — Code Generation & Formatting', () {
    test('generated code conforms to XXXX-XXXX pattern', () {
      final code = InviteService.generateCodeString();
      expect(code.length, 9);
      expect(code[4], '-');
      expect(
        RegExp(r'^[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{4}-[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{4}$').hasMatch(code),
        isTrue,
      );
    });

    test('generates diverse codes across 100 samples', () {
      final codes = <String>{};
      for (int i = 0; i < 100; i++) {
        final c = InviteService.generateCodeString();
        expect(InviteService.isValidFormat(c), isTrue);
        codes.add(c);
      }
      expect(codes.length, greaterThan(95));
    });
  });

  group('InviteService — Code Normalization', () {
    test('converts lowercase to uppercase', () {
      expect(InviteService.normalizeCode('7k9p-m4wx'), '7K9P-M4WX');
    });

    test('formats 8 contiguous characters with hyphen', () {
      expect(InviteService.normalizeCode('7k9pm4wx'), '7K9P-M4WX');
      expect(InviteService.normalizeCode('7K9PM4WX'), '7K9P-M4WX');
    });

    test('strips leading and trailing whitespaces and internal spaces', () {
      expect(InviteService.normalizeCode('  7K9P m4wx  '), '7K9P-M4WX');
    });

    test('strips non-alphanumeric punctuation and inserts hyphen', () {
      expect(InviteService.normalizeCode('7K9P_M4WX'), '7K9P-M4WX');
    });
  });

  group('InviteService — Validation', () {
    test('accepts valid Crockford code', () {
      expect(InviteService.isValidFormat('7K9P-M4WX'), isTrue);
      expect(InviteService.isValidFormat('2345-6789'), isTrue);
      expect(InviteService.isValidFormat('ABCD-EFGH'), isTrue);
      expect(InviteService.isValidFormat('JKLM-NPQR'), isTrue);
      expect(InviteService.isValidFormat('STUV-WXYZ'), isTrue);
    });

    test('accepts unformatted 8-character code via normalization', () {
      expect(InviteService.isValidFormat('7k9pm4wx'), isTrue);
      expect(InviteService.isValidFormat('23456789'), isTrue);
    });

    test('rejects forbidden confusable characters (0, 1, O, I)', () {
      expect(InviteService.isValidFormat('0K9P-M4WX'), isFalse);
      expect(InviteService.isValidFormat('1K9P-M4WX'), isFalse);
      expect(InviteService.isValidFormat('OK9P-M4WX'), isFalse);
      expect(InviteService.isValidFormat('IK9P-M4WX'), isFalse);
      expect(InviteService.isValidFormat('7K9P-M4W0'), isFalse);
      expect(InviteService.isValidFormat('7K9P-M4W1'), isFalse);
      expect(InviteService.isValidFormat('7K9P-M4WO'), isFalse);
      expect(InviteService.isValidFormat('7K9P-M4WI'), isFalse);
    });

    test('rejects invalid lengths', () {
      expect(InviteService.isValidFormat(''), isFalse);
      expect(InviteService.isValidFormat('7K9P'), isFalse);
      expect(InviteService.isValidFormat('7K9P-M4W'), isFalse); // 7 chars
      expect(InviteService.isValidFormat('7K9P-M4WXX'), isFalse); // 9 chars
      expect(InviteService.isValidFormat('7K9P-M4WX-EXTRA'), isFalse);
    });

    test('rejects non-alphanumeric characters', () {
      expect(InviteService.isValidFormat('7K9P@M4WX'), isFalse);
      expect(InviteService.isValidFormat('7K9P#M4WX'), isFalse);
    });
  });

  group('InviteService — Expiration Calculation', () {
    test('InviteInfo calculates isExpired correctly', () {
      final futureExpires = DateTime.now().toUtc().add(const Duration(minutes: 15));
      final pastExpires = DateTime.now().toUtc().subtract(const Duration(seconds: 1));

      final activeInvite = InviteInfo(
        code: '7K9P-M4WX',
        ledgerId: 'ledger_123',
        expiresAt: futureExpires,
      );
      expect(activeInvite.isExpired, isFalse);
      expect(activeInvite.remainingTime.inSeconds, greaterThan(0));

      final expiredInvite = InviteInfo(
        code: '7K9P-M4WX',
        ledgerId: 'ledger_123',
        expiresAt: pastExpires,
      );
      expect(expiredInvite.isExpired, isTrue);
      expect(expiredInvite.remainingTime, Duration.zero);
    });
  });

  group('InviteService — Exceptions', () {
    test('custom exceptions have descriptive messages', () {
      expect(
        const InvalidInviteCodeException().toString(),
        contains('Mã mời không hợp lệ'),
      );
      expect(
        const InviteExpiredException().toString(),
        contains('Mã mời đã hết hạn'),
      );
      expect(
        const LedgerCapacityException().toString(),
        contains('Sổ đã đủ tối đa 5 thành viên'),
      );
      expect(
        const AlreadyMemberException().toString(),
        contains('Bạn đã là thành viên của sổ này'),
      );
    });
  });
}
