import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/services/notification_service.dart';

void main() {
  group('Notification Threshold & Business Logic Tests (Task B3)', () {
    test('Budget threshold logic: below 80% yields no alert', () async {
      final service = NotificationService.instance;
      // Budget: 10,000,000 VND. Total: 7,000,000 VND (70%)
      final result = await service.checkBudgetThreshold(
        monthTotalVnd: 7000000,
        budgetVnd: 10000000,
        lastAlertedThreshold: 0,
      );
      expect(result, isNull);
    });

    test('Budget threshold logic: first crossing 80% returns 80', () async {
      final service = NotificationService.instance;
      // Budget: 10,000,000 VND. Total: 8,200,000 VND (82%)
      final result = await service.checkBudgetThreshold(
        monthTotalVnd: 8200000,
        budgetVnd: 10000000,
        lastAlertedThreshold: 0,
      );
      expect(result, 80);
    });

    test('Budget threshold logic: already alerted at 80% does not re-alert', () async {
      final service = NotificationService.instance;
      // Budget: 10,000,000 VND. Total: 8,900,000 VND (89%), but already alerted at 80
      final result = await service.checkBudgetThreshold(
        monthTotalVnd: 8900000,
        budgetVnd: 10000000,
        lastAlertedThreshold: 80,
      );
      expect(result, isNull);
    });

    test('Budget threshold logic: crossing 100% returns 100', () async {
      final service = NotificationService.instance;
      // Budget: 10,000,000 VND. Total: 10,500,000 VND (105%), previous alert was 80
      final result = await service.checkBudgetThreshold(
        monthTotalVnd: 10500000,
        budgetVnd: 10000000,
        lastAlertedThreshold: 80,
      );
      expect(result, 100);
    });

    test('Budget threshold logic: already alerted at 100% does not re-alert', () async {
      final service = NotificationService.instance;
      final result = await service.checkBudgetThreshold(
        monthTotalVnd: 11000000,
        budgetVnd: 10000000,
        lastAlertedThreshold: 100,
      );
      expect(result, isNull);
    });

    test('Budget threshold logic: 0 or negative budget never alerts', () async {
      final service = NotificationService.instance;
      final result = await service.checkBudgetThreshold(
        monthTotalVnd: 5000000,
        budgetVnd: 0,
        lastAlertedThreshold: 0,
      );
      expect(result, isNull);
    });

    test('Sync failure alert logic: less than 5 failures does not alert', () async {
      final service = NotificationService.instance;
      final alerted = await service.checkAndShowSyncFailure(
        failedCount: 4,
        todayDateStr: '2026-11-13',
        lastAlertDateStr: null,
      );
      expect(alerted, false);
    });

    test('Sync failure alert logic: 5 or more failures alerts if not yet alerted today', () async {
      final service = NotificationService.instance;
      final alerted = await service.checkAndShowSyncFailure(
        failedCount: 5,
        todayDateStr: '2026-11-13',
        lastAlertDateStr: '2026-11-12',
      );
      expect(alerted, true);
    });

    test('Sync failure alert logic: throttled to max 1 per day', () async {
      final service = NotificationService.instance;
      final alerted = await service.checkAndShowSyncFailure(
        failedCount: 6,
        todayDateStr: '2026-11-13',
        lastAlertDateStr: '2026-11-13', // already alerted today
      );
      expect(alerted, false);
    });

    test('Month-end date calculation: correctly identifies last day of each month', () {
      int getLastDay(int year, int month) => DateTime(year, month + 1, 0).day;

      expect(getLastDay(2026, 1), 31); // Jan
      expect(getLastDay(2026, 2), 28); // Feb non-leap
      expect(getLastDay(2024, 2), 29); // Feb leap year
      expect(getLastDay(2026, 4), 30); // Apr
      expect(getLastDay(2026, 11), 30); // Nov
      expect(getLastDay(2026, 12), 31); // Dec
    });
  });
}

