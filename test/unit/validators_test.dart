import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/utils/validators.dart';

void main() {
  group('Validators Tests', () {
    test('validateTitle tests', () {
      expect(Validators.validateTitle(null), 'Vui lòng nhập tên món đồ');
      expect(Validators.validateTitle('   '), 'Vui lòng nhập tên món đồ');
      expect(Validators.validateTitle('Cà phê muối'), null);

      final longTitle = 'a' * 101;
      expect(Validators.validateTitle(longTitle), contains('không được vượt quá 100'));
    });

    test('validateAmount tests', () {
      expect(Validators.validateAmount(0), 'Vui lòng nhập số tiền');
      expect(Validators.validateAmount(-5000), 'Vui lòng nhập số tiền');
      expect(Validators.validateAmount(1000000000), contains('tối đa là 999.999.999'));
      expect(Validators.validateAmount(45000), null);
    });

    test('validateNote tests', () {
      expect(Validators.validateNote(null), null);
      expect(Validators.validateNote('Ghi chú ngắn'), null);

      final longNote = 'b' * 501;
      expect(Validators.validateNote(longNote), contains('không được vượt quá 500'));
    });

    test('validateTakenAt tests', () {
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      expect(Validators.validateTakenAt(now), null);

      final twoDaysFuture = now + const Duration(days: 2).inMilliseconds;
      expect(Validators.validateTakenAt(twoDaysFuture), contains('không được vượt quá 1 ngày'));
    });
  });
}

