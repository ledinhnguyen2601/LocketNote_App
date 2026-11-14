import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/models/parcel_order.dart';
import 'package:locket_note/models/parcel_verdict.dart';
import 'package:locket_note/services/parcel_matcher.dart';

void main() {
  group('ParcelMatcher — Normalization Tests (P5)', () {
    test('normalizeText converts to uppercase and removes Vietnamese accents', () {
      expect(ParcelMatcher.normalizeText('Nguyễn Văn Anh'), 'NGUYENVANANH');
      expect(ParcelMatcher.normalizeText('Trần Thị Bình'), 'TRANTHIBINH');
      expect(ParcelMatcher.normalizeText('Đà Nẵng - TP. Hồ Chí Minh'), 'DANANGTPHOCHIMINH');
      expect(ParcelMatcher.normalizeText('098.765.4321'), '0987654321');
    });

    test('normalizeText preserves spaces when stripPunctuationAndSpaces is false', () {
      expect(
        ParcelMatcher.normalizeText('Nguyễn Văn Anh', stripPunctuationAndSpaces: false),
        'NGUYEN VAN ANH',
      );
      expect(
        ParcelMatcher.normalizeText('Hà Nội - Ba Đình', stripPunctuationAndSpaces: false),
        'HA NOI - BA DINH',
      );
    });

    test('normalizeText handles empty or null gracefully', () {
      expect(ParcelMatcher.normalizeText(''), '');
      expect(ParcelMatcher.normalizeText(null), '');
    });
  });

  group('ParcelMatcher — Masked String Matching Tests (P5)', () {
    test('matches phone with asterisks at identical positions', () {
      // Scanned: 098****321, Order: 0987654321
      expect(ParcelMatcher.maskedMatch('098****321', '0987654321'), isTrue);
      expect(ParcelMatcher.maskedMatch('0987654321', '098****321'), isTrue);
    });

    test('matches both masked phones', () {
      // Both: 098****321
      expect(ParcelMatcher.maskedMatch('098****321', '098****321'), isTrue);
    });

    test('rejects phone with mismatch on non-masked characters', () {
      // Different prefix
      expect(ParcelMatcher.maskedMatch('098****321', '097****321'), isFalse);
      expect(ParcelMatcher.maskedMatch('098****321', '0971234321'), isFalse);
      // Different suffix
      expect(ParcelMatcher.maskedMatch('098****321', '098****456'), isFalse);
      expect(ParcelMatcher.maskedMatch('098****321', '0987654456'), isFalse);
    });

    test('matches masked names with prefix asterisks (a*** vs Anh)', () {
      expect(ParcelMatcher.maskedMatch('a***', 'Anh'), isTrue);
      expect(ParcelMatcher.maskedMatch('N*****', 'Nguyen'), isTrue);
      expect(ParcelMatcher.maskedMatch('b***', 'Anh'), isFalse);
    });

    test('rejects unconstrained wildcard matching without length check', () {
      // '*' must not match arbitrary strings of different lengths
      expect(ParcelMatcher.maskedMatch('*', 'ANY_STRING'), isFalse);
      expect(ParcelMatcher.maskedMatch('ANY_STRING', '*'), isFalse);

      // '098*' must not match arbitrary length phone numbers
      expect(ParcelMatcher.maskedMatch('098*', '098999999999999'), isFalse);
      expect(ParcelMatcher.maskedMatch('098999999999999', '098*'), isFalse);

      // '098*' vs '09812' length difference with non-wildcard tail must fail
      expect(ParcelMatcher.maskedMatch('098*', '09812'), isFalse);
    });

    test('phoneMatches handles +84 and formatting variations', () {
      expect(ParcelMatcher.phoneMatches('+84987654321', '098****321'), isTrue);
      expect(ParcelMatcher.phoneMatches('098.765.4321', '098****321'), isTrue);
      expect(ParcelMatcher.phoneMatches('098-765-4321', '098-****-321'), isTrue);
      expect(ParcelMatcher.phoneMatches('0912345678', '098****321'), isFalse);
    });

    test('nameMatches handles masked names and fuzzy similarity', () {
      expect(ParcelMatcher.nameMatches('Nguyen Van Anh', 'N***** V** A**'), isTrue);
      expect(ParcelMatcher.nameMatches('Nguyễn Văn Anh', 'Nguyen Van Anh'), isTrue);
      expect(ParcelMatcher.nameMatches('Nguyễn Văn Anh', 'Nguyen Van An'), isTrue); // Levenshtein >= 0.8
      expect(ParcelMatcher.nameMatches('Nguyễn Văn Anh', 'Trần Thị Bình'), isFalse);
    });
  });

  group('ParcelMatcher — Fuzzy Similarity Tests (P5)', () {
    test('identical or normalized strings have similarity 1.0', () {
      expect(ParcelMatcher.fuzzySimilarity('Official Store', 'OFFICIAL STORE'), 1.0);
      expect(ParcelMatcher.fuzzySimilarity('Cửa hàng A', 'Cua hang A'), 1.0);
    });

    test('minor typo has similarity >= 0.8', () {
      // "Shopee Mall" vs "Shoppe Mall"
      final sim = ParcelMatcher.fuzzySimilarity('Shopee Mall', 'Shoppe Mall');
      expect(sim, greaterThanOrEqualTo(0.8));
    });

    test('completely different strings have low similarity < 0.5', () {
      final sim = ParcelMatcher.fuzzySimilarity('Shop Thời Trang', 'Điện Tử Gia Dụng');
      expect(sim, lessThan(0.5));
    });
  });

  group('ParcelMatcher — Verdict Rules & Scenarios (P5)', () {
    final sampleOrder = ParcelOrder.create(
      trackingCode: 'SPXVN04123456789',
      carrier: 'Shopee Express',
      shopName: 'Anker Official Store',
      recipientName: 'Nguyen Van Anh',
      recipientPhone: '0987654321',
      recipientAddress: '123 Nguyen Trai, Phuong 2, Quan 5, TP.HCM',
      amountToPay: 0,
      paymentType: 'prepaid',
      orderId: 'ORD-987654',
    );

    test('KHỚP verdict: tracking code equal AND >= 2 other fields match AND none contradicts', () {
      // Scanned label: matching tracking, matching carrier, matching phone (masked), matching shop
      const scanned = ScannedParcelData(
        trackingCode: 'SPXVN04123456789',
        carrier: 'Shopee Express',
        shopName: 'Anker Official Store',
        recipientPhone: '098****321',
        amountToPay: 0,
      );

      final result = ParcelMatcher.matchAgainstOrders([sampleOrder], scanned);
      expect(result.verdict, equals(ParcelVerdictStatus.match));
      expect(result.matchedOrder?.id, equals(sampleOrder.id));
      expect(result.isPrepaidCodAlert, isFalse);
    });

    test('CẦN XEM LẠI verdict: tracking equal but a field contradicts', () {
      // Scanned label: tracking matches, but recipient phone belongs to someone else
      const scanned = ScannedParcelData(
        trackingCode: 'SPXVN04123456789',
        carrier: 'Shopee Express',
        recipientPhone: '0912345678', // Contradiction
      );

      final result = ParcelMatcher.matchAgainstOrders([sampleOrder], scanned);
      expect(result.verdict, equals(ParcelVerdictStatus.reviewNeeded));
    });

    test('CẦN XEM LẠI verdict: tracking equal but other fields could not be read (< 2 matches)', () {
      // Scanned label: only tracking matches, nothing else readable
      const scanned = ScannedParcelData(
        trackingCode: 'SPXVN04123456789',
      );

      final result = ParcelMatcher.matchAgainstOrders([sampleOrder], scanned);
      expect(result.verdict, equals(ParcelVerdictStatus.reviewNeeded));
    });

    test('CẦN XEM LẠI verdict: no tracking read but 3+ other fields match single order', () {
      // Scanned label: tracking unreadable (torn barcode), but carrier + shop + phone match
      const scanned = ScannedParcelData(
        trackingCode: null,
        carrier: 'Shopee Express',
        shopName: 'Anker Official Store',
        recipientPhone: '098****321',
      );

      final result = ParcelMatcher.matchAgainstOrders([sampleOrder], scanned);
      expect(result.verdict, equals(ParcelVerdictStatus.reviewNeeded));
      expect(result.matchedOrder?.id, equals(sampleOrder.id));
    });

    test('KHÔNG KHỚP verdict: nothing matches', () {
      // Scanned label: completely foreign parcel
      const scanned = ScannedParcelData(
        trackingCode: 'GHN999999999',
        carrier: 'GHN',
        recipientPhone: '0901112233',
        amountToPay: 300000,
      );

      final result = ParcelMatcher.matchAgainstOrders([sampleOrder], scanned);
      expect(result.verdict, equals(ParcelVerdictStatus.mismatch));
      expect(result.advisoryText, contains('Không tìm thấy đơn tương ứng'));
      expect(result.advisoryText, contains('Đừng trả tiền (COD)'));
    });

    test('Prepaid vs COD Scam Warning: order was prepaid but parcel asks COD > 0', () {
      // Order is prepaid (0₫), parcel label says COD: 250.000₫
      const scanned = ScannedParcelData(
        trackingCode: 'SPXVN04123456789',
        carrier: 'Shopee Express',
        recipientPhone: '098****321',
        amountToPay: 250000, // Fraudulent COD!
      );

      final result = ParcelMatcher.matchAgainstOrders([sampleOrder], scanned);
      expect(result.isPrepaidCodAlert, isTrue);
      expect(result.verdict, equals(ParcelVerdictStatus.reviewNeeded));
      expect(result.advisoryText, contains('đã thanh toán trước'));
      expect(result.advisoryText, contains('thu tiền COD'));
    });

    test('Tie break: multiple pending orders tie with equal matches', () {
      final orderA = ParcelOrder.create(
        trackingCode: 'SPXVN04123456789',
        carrier: 'Shopee Express',
        recipientPhone: '0987654321',
      );
      final orderB = ParcelOrder.create(
        trackingCode: 'SPXVN04123456789',
        carrier: 'Shopee Express',
        recipientPhone: '0987654321',
      );

      const scanned = ScannedParcelData(
        trackingCode: 'SPXVN04123456789',
        carrier: 'Shopee Express',
        recipientPhone: '098****321',
      );

      final result = ParcelMatcher.matchAgainstOrders([orderA, orderB], scanned);
      expect(result.tiedOrders.length, equals(2));
      expect(result.verdict, equals(ParcelVerdictStatus.reviewNeeded));
      expect(result.advisoryText, contains('nhiều đơn hàng cùng khớp'));
    });

    test('Prepaid vs COD Scam Alert triggers when tracking is unreadable and 3+ fields match', () {
      // Order is prepaid (0₫), tracking unreadable (null or empty)
      // but carrier + shop + phone match (matchCount = 3), parcel asks 200.000₫ COD
      const scanned = ScannedParcelData(
        trackingCode: null,
        carrier: 'Shopee Express',
        shopName: 'Anker Official Store',
        recipientPhone: '098****321',
        amountToPay: 200000, // Fraudulent COD!
      );

      final eval = ParcelMatcher.evaluateOrder(sampleOrder, scanned);
      expect(eval.isPrepaidCodAlert, isTrue);
      expect(eval.verdict, equals(ParcelVerdictStatus.reviewNeeded));
      expect(eval.advisoryText, equals(ParcelMatcher.prepaidCodAlertText));

      final result = ParcelMatcher.matchAgainstOrders([sampleOrder], scanned);
      expect(result.isPrepaidCodAlert, isTrue);
      expect(result.verdict, equals(ParcelVerdictStatus.reviewNeeded));
      expect(result.matchedOrder?.id, equals(sampleOrder.id));
      expect(result.advisoryText, equals(ParcelMatcher.prepaidCodAlertText));
      expect(result.comparisons.any((c) => c.fieldKey == 'amountToPay' && c.isContradiction), isTrue);
    });

    test('Prepaid vs COD Scam Alert preserved when no candidate matches tracking (fallback)', () {
      // Order is prepaid, scanned parcel has mismatched tracking and only carrier matches
      // So candidate fails matchCount >= 3, dropping to fallback, but flagged COD alert!
      const scanned = ScannedParcelData(
        trackingCode: 'VTP999999999',
        carrier: 'Viettel Post', // Different carrier
        recipientPhone: '0911112222', // Different phone
        amountToPay: 350000, // Fraudulent COD on prepaid!
      );

      final result = ParcelMatcher.matchAgainstOrders([sampleOrder], scanned);
      expect(result.isPrepaidCodAlert, isTrue);
      expect(result.verdict, equals(ParcelVerdictStatus.mismatch));
      expect(result.matchedOrder?.id, equals(sampleOrder.id));
      expect(result.advisoryText, contains('Không tìm thấy đơn tương ứng'));
      expect(result.comparisons.isNotEmpty, isTrue);
    });

    test('Empty pending orders list returns KHÔNG KHỚP with P6 scam text', () {
      const scanned = ScannedParcelData(
        trackingCode: 'SPXVN04123456789',
      );

      final result = ParcelMatcher.matchAgainstOrders([], scanned);
      expect(result.verdict, equals(ParcelVerdictStatus.mismatch));
      expect(result.advisoryText, equals(ParcelMatcher.scamWarningText));
    });
  });

  group('ParcelOrder — Proof Results JSON Deserialization (P7)', () {
    test('deserializes Map resultsJson structure with comparisons', () {
      final comparisons = [
        const FieldComparison(
          fieldKey: 'carrier',
          fieldLabel: 'Đơn vị vận chuyển',
          orderValue: 'Shopee Express',
          parcelValue: 'Shopee Express',
          status: FieldMatchStatus.match,
        ),
        const FieldComparison(
          fieldKey: 'amountToPay',
          fieldLabel: 'Tiền thu (COD)',
          orderValue: 'Đã thanh toán (0₫)',
          parcelValue: '250000₫',
          status: FieldMatchStatus.mismatch,
          isContradiction: true,
          note: 'Cảnh báo COD',
        ),
      ];

      final matchResult = ParcelMatchResult(
        verdict: ParcelVerdictStatus.reviewNeeded,
        comparisons: comparisons,
        isPrepaidCodAlert: true,
        advisoryText: ParcelMatcher.prepaidCodAlertText,
      );

      final jsonStr = matchResult.toJson();
      final decoded = jsonDecode(jsonStr);

      expect(decoded, isA<Map<String, dynamic>>());
      final list = (decoded['comparisons'] as List<dynamic>?) ?? [];
      final parsed = list.map((c) => FieldComparison.fromMap(Map<String, dynamic>.from(c as Map))).toList();

      expect(parsed.length, equals(2));
      expect(parsed[0].fieldKey, equals('carrier'));
      expect(parsed[0].status, equals(FieldMatchStatus.match));
      expect(parsed[1].fieldKey, equals('amountToPay'));
      expect(parsed[1].isContradiction, isTrue);
    });

    test('deserializes legacy List resultsJson structure', () {
      final comparisons = [
        const FieldComparison(
          fieldKey: 'trackingCode',
          fieldLabel: 'Mã vận đơn',
          orderValue: 'SPX123',
          parcelValue: 'SPX123',
          status: FieldMatchStatus.match,
        ),
      ];

      final jsonStr = jsonEncode(comparisons.map((c) => c.toMap()).toList());
      final decoded = jsonDecode(jsonStr);

      expect(decoded, isA<List<dynamic>>());
      final parsed = (decoded as List)
          .map((c) => FieldComparison.fromMap(Map<String, dynamic>.from(c as Map)))
          .toList();

      expect(parsed.length, equals(1));
      expect(parsed[0].fieldKey, equals('trackingCode'));
      expect(parsed[0].status, equals(FieldMatchStatus.match));
    });
  });
}
