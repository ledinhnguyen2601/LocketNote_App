import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/services/meter_calculator.dart';

void main() {
  group('Meter Calculation Tests (SPEC_METER M5)', () {
    test('Case 1: Fractional reading (02614.3 to 02771.0 @ 3,500 d/kWh) gives 156.7 kWh and 548,450 d', () {
      // 02614.3 -> 26143 tenths
      // 02771.0 -> 27710 tenths
      final result = MeterCalculator.calculate(
        currentTenths: 27710,
        previousTenths: 26143,
        unitPrice: 3500,
        fixedFee: 0,
        counterDigits: 5,
      );

      expect(result.isBaseline, isFalse);
      expect(result.consumptionTenths, equals(1567)); // 156.7 kWh
      expect(result.formattedConsumption(unitLabel: 'kWh'), equals('156.7 kWh'));
      expect(result.amountVnd, equals(548450)); // (1567 * 3500 + 5) ~/ 10 = 548450
    });

    test('Case 2: Whole digit reading (02614 to 02771 @ 3,500 d/kWh) gives 157.0 kWh and 549,500 d', () {
      // 02614 -> 26140 tenths
      // 02771 -> 27710 tenths
      final result = MeterCalculator.calculate(
        currentTenths: 27710,
        previousTenths: 26140,
        unitPrice: 3500,
        fixedFee: 0,
        counterDigits: 5,
      );

      expect(result.isBaseline, isFalse);
      expect(result.consumptionTenths, equals(1570)); // 157.0 kWh
      expect(result.formattedConsumption(unitLabel: 'kWh'), equals('157.0 kWh'));
      expect(result.amountVnd, equals(549500)); // (1570 * 3500 + 5) ~/ 10 = 549500
    });

    test('Integer round-half-up: rounds half up at .5 and rounds down at .4', () {
      // consumptionTenths = 1 (0.1 kWh), unitPrice = 3525
      // Product: 1 * 3525 = 3525. (3525 + 5) ~/ 10 = 3530 ~/ 10 = 353 (rounded up from 352.5)
      final roundUpResult = MeterCalculator.calculate(
        currentTenths: 11,
        previousTenths: 10,
        unitPrice: 3525,
      );
      expect(roundUpResult.amountVnd, equals(353));

      // Product: 1 * 3524 = 3524. (3524 + 5) ~/ 10 = 3529 ~/ 10 = 352 (rounded down from 352.4)
      final roundDownResult = MeterCalculator.calculate(
        currentTenths: 11,
        previousTenths: 10,
        unitPrice: 3524,
      );
      expect(roundDownResult.amountVnd, equals(352));
    });

    test('Fixed fee is added to total amount', () {
      final result = MeterCalculator.calculate(
        currentTenths: 27710,
        previousTenths: 26143,
        unitPrice: 3500,
        fixedFee: 15000,
      );
      expect(result.amountVnd, equals(548450 + 15000));
    });

    test('Baseline resolution (M4): null previousTenths marks reading as baseline with 0 consumption & 0 VND', () {
      final result = MeterCalculator.calculate(
        currentTenths: 26143,
        previousTenths: null,
        unitPrice: 3500,
      );

      expect(result.isBaseline, isTrue);
      expect(result.consumptionTenths, equals(0));
      expect(result.amountVnd, equals(0));
    });

    test('Dial turnover detection (M5): flags rollover when current < previous', () {
      // 5-digit meter: previous = 99850 (998500 tenths), current = 00120 (1200 tenths)
      final unconfirmedResult = MeterCalculator.calculate(
        currentTenths: 1200,
        previousTenths: 998500,
        unitPrice: 3500,
        counterDigits: 5,
        dialTurnoverConfirmed: false,
      );

      expect(unconfirmedResult.isDialRolloverPossible, isTrue);
      expect(unconfirmedResult.isDialRolloverApplied, isFalse);

      // When confirmed by user:
      // Adds 10^5 * 10 = 1,000,000 tenths.
      // Consumption: (1200 + 1000000) - 998500 = 2700 tenths (270.0 kWh)
      final confirmedResult = MeterCalculator.calculate(
        currentTenths: 1200,
        previousTenths: 998500,
        unitPrice: 3500,
        counterDigits: 5,
        dialTurnoverConfirmed: true,
      );

      expect(confirmedResult.isDialRolloverApplied, isTrue);
      expect(confirmedResult.consumptionTenths, equals(2700));
      expect(confirmedResult.formattedConsumption(unitLabel: 'kWh'), equals('270.0 kWh'));
      expect(confirmedResult.amountVnd, equals(945000)); // (2700 * 3500 + 5) ~/ 10 = 945000
    });

    test('3x historical consumption spike warning (M5)', () {
      // Average of last 3 periods: 100.0 kWh (1000 tenths each)
      final history = [1000, 1000, 1000];

      // Current consumption = 350.0 kWh (3500 tenths) -> 3.5x average (> 3x triggers warning)
      final spikeResult = MeterCalculator.calculate(
        currentTenths: 5500,
        previousTenths: 2000, // consumption = 3500
        unitPrice: 3500,
        historicalPeriodConsumptionsTenths: history,
      );

      expect(spikeResult.isSpikeWarning, isTrue);
      expect(spikeResult.spikeRatio, equals(3.5));
      expect(spikeResult.averageHistoricalConsumptionTenths, equals(1000));

      // Current consumption = 250.0 kWh (2500 tenths) -> 2.5x average (<= 3x does not trigger warning)
      final normalResult = MeterCalculator.calculate(
        currentTenths: 4500,
        previousTenths: 2000, // consumption = 2500
        unitPrice: 3500,
        historicalPeriodConsumptionsTenths: history,
      );

      expect(normalResult.isSpikeWarning, isFalse);
    });
  });
}
