import 'dart:math' as math;

class MeterCalculationResult {
  final bool isBaseline;
  final int consumptionTenths;
  final int amountVnd; // Integer VND
  final bool isDialRolloverPossible;
  final bool isDialRolloverApplied;
  final bool isSpikeWarning;
  final double? spikeRatio;
  final int? averageHistoricalConsumptionTenths;

  const MeterCalculationResult({
    required this.isBaseline,
    required this.consumptionTenths,
    required this.amountVnd,
    this.isDialRolloverPossible = false,
    this.isDialRolloverApplied = false,
    this.isSpikeWarning = false,
    this.spikeRatio,
    this.averageHistoricalConsumptionTenths,
  });

  factory MeterCalculationResult.baseline() {
    return const MeterCalculationResult(
      isBaseline: true,
      consumptionTenths: 0,
      amountVnd: 0,
    );
  }

  String formattedConsumption({String unitLabel = 'kWh'}) {
    return '${(consumptionTenths / 10).toStringAsFixed(1)} $unitLabel';
  }
}

class MeterCalculator {
  /// Calculates consumption and cost using integer arithmetic (round-half-up).
  ///
  /// M5 Formula:
  /// amountVnd = ((consumptionTenths * unitPrice + 5) ~/ 10) + fixedFee
  static MeterCalculationResult calculate({
    required int currentTenths,
    int? previousTenths,
    required int unitPrice,
    int fixedFee = 0,
    int counterDigits = 5,
    bool dialTurnoverConfirmed = false,
    List<int>? historicalPeriodConsumptionsTenths,
  }) {
    // 1. Baseline detection (M4)
    if (previousTenths == null) {
      return MeterCalculationResult.baseline();
    }

    var consumptionTenths = currentTenths - previousTenths;
    var isRolloverApplied = false;

    // 2. Rollover detection (M5)
    if (consumptionTenths < 0) {
      if (!dialTurnoverConfirmed) {
        return const MeterCalculationResult(
          isBaseline: false,
          consumptionTenths: 0,
          amountVnd: 0,
          isDialRolloverPossible: true,
        );
      }
      final rolloverTenths = math.pow(10, counterDigits).toInt() * 10;
      consumptionTenths = (currentTenths + rolloverTenths) - previousTenths;
      isRolloverApplied = true;
    }

    // 3. Integer round-half-up formula: (consumptionTenths * unitPrice + 5) ~/ 10 + fixedFee
    final baseAmount = (consumptionTenths * unitPrice + 5) ~/ 10;
    final totalAmount = baseAmount + fixedFee;

    // 4. 3x historical consumption spike warning
    var isSpike = false;
    double? spikeRatio;
    int? avgTenths;

    if (historicalPeriodConsumptionsTenths != null && historicalPeriodConsumptionsTenths.isNotEmpty) {
      final sampleCount = math.min(3, historicalPeriodConsumptionsTenths.length);
      final sum = historicalPeriodConsumptionsTenths.take(sampleCount).reduce((a, b) => a + b);
      avgTenths = sum ~/ sampleCount;

      if (avgTenths > 0 && consumptionTenths > (3 * avgTenths)) {
        isSpike = true;
        spikeRatio = consumptionTenths / avgTenths;
      }
    }

    return MeterCalculationResult(
      isBaseline: false,
      consumptionTenths: consumptionTenths,
      amountVnd: totalAmount,
      isDialRolloverPossible: false,
      isDialRolloverApplied: isRolloverApplied,
      isSpikeWarning: isSpike,
      spikeRatio: spikeRatio,
      averageHistoricalConsumptionTenths: avgTenths,
    );
  }
}
