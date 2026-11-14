import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/services/meter_ocr_parser.dart';

void main() {
  group('MeterOcrParser Candidate Extraction Tests (SPEC_METER M3)', () {
    test('Extracts clean 5-digit sequence', () {
      const rawText = '''
        EMIC
        220V 50Hz
        02771
        Made in Vietnam
      ''';

      final candidates = MeterOcrParser.parse(
        rawText: rawText,
        targetDigits: 5,
        hasRedDecimalDigit: false,
      );

      expect(candidates, isNotEmpty);
      expect(candidates.first.digits, equals('02771'));
      expect(candidates.first.valueTenths, equals(27710));
      expect(candidates.first.confusionCorrections, equals(0));
    });

    test('Extracts sequence with explicit decimal point or comma', () {
      const rawWithDot = 'Số công tơ: 02614.3 kWh';
      final candidatesDot = MeterOcrParser.parse(
        rawText: rawWithDot,
        targetDigits: 5,
        hasRedDecimalDigit: true,
      );

      expect(candidatesDot, isNotEmpty);
      expect(candidatesDot.first.digits, equals('026143'));
      expect(candidatesDot.first.hasDecimal, isTrue);
      expect(candidatesDot.first.valueTenths, equals(26143));

      const rawWithComma = '02614,3';
      final candidatesComma = MeterOcrParser.parse(
        rawText: rawWithComma,
        targetDigits: 5,
        hasRedDecimalDigit: true,
      );

      expect(candidatesComma, isNotEmpty);
      expect(candidatesComma.first.digits, equals('026143'));
      expect(candidatesComma.first.hasDecimal, isTrue);
      expect(candidatesComma.first.valueTenths, equals(26143));
    });

    test('Extracts space-collapsed drum sequences', () {
      const rawSpaced = '0 2 7 7 1';
      final candidates = MeterOcrParser.parse(
        rawText: rawSpaced,
        targetDigits: 5,
      );

      expect(candidates, isNotEmpty);
      expect(candidates.first.digits, equals('02771'));
    });

    test('Recovers common OCR character confusions: O->0, l/I->1, S->5, B->8', () {
      const rawConfused = 'O277l'; // 'O' -> 0, 'l' -> 1 => 02771
      final candidates = MeterOcrParser.parse(
        rawText: rawConfused,
        targetDigits: 5,
      );

      expect(candidates, isNotEmpty);
      expect(candidates.first.digits, equals('02771'));
      expect(candidates.first.confusionCorrections, equals(2));

      const rawConfused2 = 'S48B0'; // 'S' -> 5, 'B' -> 8 => 54880
      final candidates2 = MeterOcrParser.parse(
        rawText: rawConfused2,
        targetDigits: 5,
      );

      expect(candidates2, isNotEmpty);
      expect(candidates2.first.digits, equals('54880'));
    });

    test('Suppresses non-counter noise (<4 digits or >7 digits)', () {
      const rawNoise = '''
        220V
        50Hz
        10(40)A
        123
      ''';

      final candidates = MeterOcrParser.parse(rawText: rawNoise);
      expect(candidates, isEmpty);
    });

    test('Distinguishes whole drum vs fractional red drum', () {
      // 6 digits scanned on a 5-digit meter
      const rawSixDigits = '026143';

      final withRedDrum = MeterOcrParser.parse(
        rawText: rawSixDigits,
        targetDigits: 5,
        hasRedDecimalDigit: true,
      );
      // Last digit is tenths -> 2614.3 kWh = 26143 tenths
      expect(withRedDrum.first.valueTenths, equals(26143));

      final withoutRedDrum = MeterOcrParser.parse(
        rawText: rawSixDigits,
        targetDigits: 6,
        hasRedDecimalDigit: false,
      );
      // Whole integer -> 26143.0 kWh = 261430 tenths
      expect(withoutRedDrum.first.valueTenths, equals(261430));
    });

    test('Handles empty and unreadable inputs gracefully', () {
      expect(MeterOcrParser.parse(rawText: ''), isEmpty);
      expect(MeterOcrParser.parse(rawText: '   \n  \t '), isEmpty);
      expect(MeterOcrParser.parse(rawText: 'ABC DEF GHI'), isEmpty);
    });
  });
}
