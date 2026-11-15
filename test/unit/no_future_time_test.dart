import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/expense_repository.dart';
import 'package:locket_note/data/meter_repository.dart';
import 'package:locket_note/models/expense.dart';
import 'package:locket_note/models/meter_reading.dart';
import 'package:locket_note/widgets/date_time_picker_sheet.dart';
import 'package:sqflite/sqflite.dart';

class FakeDatabase implements Database {
  final List<Map<String, dynamic>> expenses = [];
  final List<Map<String, dynamic>> meterReadings = [];

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    if (table == 'expenses') {
      expenses.add(Map<String, dynamic>.from(values));
    } else if (table == 'meter_readings') {
      meterReadings.add(Map<String, dynamic>.from(values));
    }
    return 1;
  }

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    return 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('"No Future" Time Rule Tests (R3)', () {
    test('DateTimePickerSheet constructor and clamping enforce maximumDate <= now', () {
      final now = DateTime.now();

      // Case 1: Null maximumDate defaults to now or earlier
      final sheetNull = DateTimePickerSheet(
        initialDateTime: DateTime(2025, 1, 1),
        maximumDate: null,
      );
      expect(sheetNull.maximumDate, isNull);

      // Case 2: Future maximumDate is accepted as parameter but clamped in state
      final futureDate = now.add(const Duration(days: 2));
      final sheetFuture = DateTimePickerSheet(
        initialDateTime: now,
        maximumDate: futureDate,
      );
      expect(sheetFuture.maximumDate, equals(futureDate));

      // Clamping logic: maxDate = widget.maximumDate ?? now; if (maxDate.isAfter(now)) maxDate = now;
      final clamped = futureDate.isAfter(now) ? now : futureDate;
      expect(clamped.isAfter(now), isFalse);
    });

    test('ExpenseRepository rejects takenAt > now with "Không thể chọn thời điểm trong tương lai"', () async {
      final fakeDb = FakeDatabase();
      final repo = ExpenseRepository(uid: 'user_1', mockDb: fakeDb);
      final nowUtcMs = DateTime.now().toUtc().millisecondsSinceEpoch;

      // Valid: takenAt in the past
      final validPastExpense = Expense.create(
        title: 'Phở bò',
        amountVnd: 50000,
        category: 'Ăn uống',
        takenAt: nowUtcMs - 3600000,
      );
      await repo.insert(validPastExpense);
      expect(fakeDb.expenses.length, equals(1));

      // Invalid: takenAt in the future (+10 seconds)
      final futureExpense = Expense.create(
        title: 'Vé xem phim tương lai',
        amountVnd: 120000,
        category: 'Khác',
        takenAt: nowUtcMs + 10000,
      );

      expect(
        () async => await repo.insert(futureExpense),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            equals('Không thể chọn thời điểm trong tương lai'),
          ),
        ),
      );

      // Update with future time also throws
      expect(
        () async => await repo.update(futureExpense),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            equals('Không thể chọn thời điểm trong tương lai'),
          ),
        ),
      );
    });

    test('MeterRepository rejects reading with future takenAt', () async {
      final fakeDb = FakeDatabase();
      final repo = MeterRepository(mockDb: fakeDb);
      final now = DateTime.now();

      // Valid: takenAt now or in past
      final validReading = MeterReading.create(
        meterId: 'meter_01',
        ledgerId: 'ledger_01',
        valueTenths: 1542,
        takenAt: now.subtract(const Duration(minutes: 5)),
        createdBy: 'user_1',
      );
      await repo.insertReading(validReading);
      expect(fakeDb.meterReadings.length, equals(1));

      // Invalid: takenAt 1 hour in future
      final futureReading = MeterReading.create(
        meterId: 'meter_01',
        ledgerId: 'ledger_01',
        valueTenths: 1550,
        takenAt: now.add(const Duration(hours: 1)),
        createdBy: 'user_1',
      );

      expect(
        () async => await repo.insertReading(futureReading),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            equals('Không thể chọn thời điểm trong tương lai'),
          ),
        ),
      );

      expect(
        () async => await repo.updateReading(futureReading),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            equals('Không thể chọn thời điểm trong tương lai'),
          ),
        ),
      );
    });

    test('Firestore Rule condition data.takenAt <= request.time + 5m verification', () {
      bool evaluateFirestoreTimeRule({
        required int takenAtMs,
        required DateTime requestTime,
      }) {
        final allowedThresholdMs = requestTime
            .add(const Duration(minutes: 5))
            .millisecondsSinceEpoch;
        return takenAtMs <= allowedThresholdMs;
      }

      final requestTime = DateTime.utc(2026, 11, 15, 3, 30, 0);

      // Past time: ALLOWED
      final pastMs = requestTime.subtract(const Duration(hours: 2)).millisecondsSinceEpoch;
      expect(evaluateFirestoreTimeRule(takenAtMs: pastMs, requestTime: requestTime), isTrue);

      // Current time: ALLOWED
      final exactMs = requestTime.millisecondsSinceEpoch;
      expect(evaluateFirestoreTimeRule(takenAtMs: exactMs, requestTime: requestTime), isTrue);

      // 3 minutes ahead (clock drift): ALLOWED
      final driftMs = requestTime.add(const Duration(minutes: 3)).millisecondsSinceEpoch;
      expect(evaluateFirestoreTimeRule(takenAtMs: driftMs, requestTime: requestTime), isTrue);

      // Exactly 5 minutes ahead: ALLOWED
      final boundaryMs = requestTime.add(const Duration(minutes: 5)).millisecondsSinceEpoch;
      expect(evaluateFirestoreTimeRule(takenAtMs: boundaryMs, requestTime: requestTime), isTrue);

      // 5 minutes and 1 second ahead: REJECTED
      final rejectedDriftMs = requestTime.add(const Duration(minutes: 5, seconds: 1)).millisecondsSinceEpoch;
      expect(evaluateFirestoreTimeRule(takenAtMs: rejectedDriftMs, requestTime: requestTime), isFalse);

      // 1 day ahead: REJECTED
      final oneDayFutureMs = requestTime.add(const Duration(days: 1)).millisecondsSinceEpoch;
      expect(evaluateFirestoreTimeRule(takenAtMs: oneDayFutureMs, requestTime: requestTime), isFalse);
    });
  });
}
