import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/utils/date_format.dart';

void main() {
  group('AppDateFormat Tests', () {
    test('formatDate and formatTime produce valid strings', () {
      final utcMs = DateTime.utc(2026, 11, 11, 8, 30).millisecondsSinceEpoch;
      final formatted = AppDateFormat.formatDate(utcMs);
      expect(formatted, contains('2026'));
      expect(formatted, contains('/11/'));

      final timeFormatted = AppDateFormat.formatTime(utcMs);
      expect(timeFormatted, matches(r'^\d{2}:\d{2}$'));
    });

    test('startOfMonthUtc and endOfMonthUtc encompass whole month', () {
      final start = AppDateFormat.startOfMonthUtc(2026, 11);
      final end = AppDateFormat.endOfMonthUtc(2026, 11);

      expect(end, greaterThan(start));
      final duration = Duration(milliseconds: end - start);
      // November has 30 days -> ~30 days in duration
      expect(duration.inDays, 29); // 29 days and 23 hours
    });

    test('formatMonthYear outputs MM/yyyy', () {
      final dt = DateTime(2026, 11, 15);
      expect(AppDateFormat.formatMonthYear(dt), '11/2026');
    });
  });
}

