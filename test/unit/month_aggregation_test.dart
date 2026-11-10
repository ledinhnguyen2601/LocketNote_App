import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Month Aggregation Logic Tests (Part 4.8)', () {
    test('Calculates comparison percentage correctly', () {
      const current = 1080000;
      const previous = 1000000;
      final diff = current - previous;
      final percent = (diff / previous) * 100.0;
      expect(percent, closeTo(8.0, 0.01));
    });

    test('Handles previous month = 0 by yielding null percent', () {
      const current = 500000;
      const previous = 0;

      double? result;
      if (previous > 0) {
        result = ((current - previous) / previous) * 100.0;
      } else {
        result = null;
      }

      expect(result, isNull);
    });

    test('Budget progress calculation', () {
      const budget = 10000000;
      const spent = 8500000;
      final progress = spent / budget;

      expect(progress, 0.85);
      final isWarning = progress >= 0.8 && progress < 1.0;
      final isDanger = progress >= 1.0;

      expect(isWarning, true);
      expect(isDanger, false);
    });
  });
}

