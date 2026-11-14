import 'dart:math';
import 'package:locket_note/models/parcel_order.dart';
import 'package:locket_note/models/parcel_verdict.dart';

/// Pure Dart matching engine for Phase E (Parcel Check).
/// Implements normalization, masked matching, fuzzy similarity (>= 0.8),
/// and P5 verdict calculations.
class ParcelMatcher {
  static const double fuzzySimilarityThreshold = 0.8;

  static const String scamWarningText =
      'Không tìm thấy đơn tương ứng trong danh sách bạn đã lưu. '
      'Đừng trả tiền (COD) hay đọc mã OTP trước khi xác minh với người đặt hoặc trong ứng dụng sàn.';

  static const String prepaidCodAlertText =
      'Cảnh báo: Đơn hàng trên sàn đã thanh toán trước (0₫) nhưng kiện hàng này yêu cầu thu tiền COD! '
      'Tuyệt đối không nhận hoặc trả tiền trước khi kiểm tra lại ứng dụng sàn.';

  /// Normalizes Vietnamese text: converts to uppercase, removes diacritics/accents,
  /// and optionally strips non-alphanumeric punctuation and whitespaces.
  static String normalizeText(String? input, {bool stripPunctuationAndSpaces = true}) {
    if (input == null || input.isEmpty) return '';

    var result = input.toUpperCase();

    // Map Vietnamese accented characters to ASCII equivalents
    const accentMap = {
      'A': ['À', 'Á', 'Ả', 'Ã', 'Ạ', 'Ă', 'Ằ', 'Ắ', 'Ẳ', 'Ẵ', 'Ặ', 'Â', 'Ầ', 'Ấ', 'Ẩ', 'Ẫ', 'Ậ'],
      'E': ['È', 'É', 'Ẻ', 'Ẽ', 'Ẹ', 'Ê', 'Ề', 'Ế', 'Ể', 'Ễ', 'Ệ'],
      'I': ['Ì', 'Í', 'Ỉ', 'Ĩ', 'Ị'],
      'O': ['Ò', 'Ó', 'Ỏ', 'Õ', 'Ọ', 'Ô', 'Ồ', 'Ố', 'Ổ', 'Ỗ', 'Ộ', 'Ơ', 'Ờ', 'Ớ', 'Ở', 'Ỡ', 'Ợ'],
      'U': ['Ù', 'Ú', 'Ủ', 'Ũ', 'Ụ', 'Ư', 'Ừ', 'Ứ', 'Ử', 'Ữ', 'Ự'],
      'Y': ['Ỳ', 'Ý', 'Ỷ', 'Ỹ', 'Ỵ'],
      'D': ['Đ'],
    };

    accentMap.forEach((replacement, accentedChars) {
      for (final char in accentedChars) {
        result = result.replaceAll(char, replacement);
      }
    });

    if (stripPunctuationAndSpaces) {
      // Keep only alphanumeric characters and asterisks (for masked comparison)
      result = result.replaceAll(RegExp(r'[^A-Z0-9*]'), '');
    } else {
      result = result.replaceAll(RegExp(r'\s+'), ' ').trim();
    }

    return result;
  }

  /// Compares masked values (e.g. `a***` or `098****321`) by comparing
  /// only the visible characters at their exact positions.
  static bool maskedMatch(String a, String b) {
    final normA = normalizeText(a, stripPunctuationAndSpaces: true);
    final normB = normalizeText(b, stripPunctuationAndSpaces: true);

    if (normA.isEmpty && normB.isEmpty) return true;
    if (normA.isEmpty || normB.isEmpty) return false;

    // Direct match
    if (normA == normB) return true;

    // Standard masked comparison: if lengths are equal
    if (normA.length == normB.length) {
      for (var i = 0; i < normA.length; i++) {
        final charA = normA[i];
        final charB = normB[i];
        if (charA == '*' || charB == '*') {
          continue; // Asterisk matches any character
        }
        if (charA != charB) {
          return false;
        }
      }
      return true;
    }

    // If one contains '*' and lengths differ slightly (e.g. prefix masks like "A***" vs "ANH")
    final minLen = min(normA.length, normB.length);
    for (var i = 0; i < minLen; i++) {
      final charA = normA[i];
      final charB = normB[i];
      if (charA == '*' || charB == '*') {
        continue;
      }
      if (charA != charB) {
        return false;
      }
    }

    // Check remaining characters: if the longer string has only '*'
    if (normA.length > minLen) {
      final remainingA = normA.substring(minLen);
      if (remainingA.replaceAll('*', '').isEmpty) {
        return true;
      }
    } else if (normB.length > minLen) {
      final remainingB = normB.substring(minLen);
      if (remainingB.replaceAll('*', '').isEmpty) {
        return true;
      }
    }

    return false;
  }

  /// Calculates Levenshtein distance between two strings.
  static int levenshteinDistance(String s1, String s2) {
    if (s1 == s2) return 0;
    if (s1.isEmpty) return s2.length;
    if (s2.isEmpty) return s1.length;

    var v0 = List<int>.generate(s2.length + 1, (i) => i);
    var v1 = List<int>.filled(s2.length + 1, 0);

    for (var i = 0; i < s1.length; i++) {
      v1[0] = i + 1;

      for (var j = 0; j < s2.length; j++) {
        final cost = (s1[i] == s2[j]) ? 0 : 1;
        v1[j + 1] = min(v1[j] + 1, min(v0[j + 1] + 1, v0[j] + cost));
      }

      for (var j = 0; j <= s2.length; j++) {
        v0[j] = v1[j];
      }
    }

    return v0[s2.length];
  }

  /// Accent-insensitive string similarity ratio (0.0 to 1.0).
  static double fuzzySimilarity(String s1, String s2) {
    final norm1 = normalizeText(s1, stripPunctuationAndSpaces: false);
    final norm2 = normalizeText(s2, stripPunctuationAndSpaces: false);

    if (norm1.isEmpty && norm2.isEmpty) return 1.0;
    if (norm1.isEmpty || norm2.isEmpty) return 0.0;
    if (norm1 == norm2) return 1.0;

    final distance = levenshteinDistance(norm1, norm2);
    final maxLen = max(norm1.length, norm2.length);
    if (maxLen == 0) return 1.0;

    final ratio = 1.0 - (distance / maxLen);
    return ratio < 0.0 ? 0.0 : ratio;
  }

  /// Checks if two phone numbers match (handles masked numbers, country codes, spaces).
  static bool phoneMatches(String? phoneOrder, String? phoneParcel) {
    if (phoneOrder == null || phoneOrder.trim().isEmpty) return false;
    if (phoneParcel == null || phoneParcel.trim().isEmpty) return false;

    // Normalize phone numbers (replace leading +84 or 84 with 0)
    String cleanPhone(String p) {
      var s = p.replaceAll(RegExp(r'[^0-9*]'), '');
      if (s.startsWith('84') && s.length >= 11) {
        s = '0${s.substring(2)}';
      }
      return s;
    }

    final p1 = cleanPhone(phoneOrder);
    final p2 = cleanPhone(phoneParcel);

    return maskedMatch(p1, p2);
  }

  /// Checks if two recipient names match (supports exact, masked, or fuzzy similarity >= 0.8).
  static bool nameMatches(String? nameOrder, String? nameParcel) {
    if (nameOrder == null || nameOrder.trim().isEmpty) return false;
    if (nameParcel == null || nameParcel.trim().isEmpty) return false;

    // Try masked matching across words if asterisks are present
    if (nameOrder.contains('*') || nameParcel.contains('*')) {
      final wordsOrder = nameOrder.trim().split(RegExp(r'\s+'));
      final wordsParcel = nameParcel.trim().split(RegExp(r'\s+'));

      if (wordsOrder.length == wordsParcel.length) {
        var allWordsMatch = true;
        for (var i = 0; i < wordsOrder.length; i++) {
          if (!maskedMatch(wordsOrder[i], wordsParcel[i])) {
            allWordsMatch = false;
            break;
          }
        }
        if (allWordsMatch) return true;
      }
    }

    // Accent-insensitive similarity >= 0.8
    final similarity = fuzzySimilarity(nameOrder, nameParcel);
    return similarity >= fuzzySimilarityThreshold;
  }

  /// Checks if two shop names match (fuzzy similarity >= 0.8).
  static bool shopMatches(String? shopOrder, String? shopParcel) {
    if (shopOrder == null || shopOrder.trim().isEmpty) return false;
    if (shopParcel == null || shopParcel.trim().isEmpty) return false;

    final similarity = fuzzySimilarity(shopOrder, shopParcel);
    return similarity >= fuzzySimilarityThreshold;
  }

  /// Checks if carrier matches.
  static bool carrierMatches(String? carrierOrder, String? carrierParcel) {
    if (carrierOrder == null || carrierOrder.trim().isEmpty) return false;
    if (carrierParcel == null || carrierParcel.trim().isEmpty) return false;

    final normOrder = normalizeText(carrierOrder);
    final normParcel = normalizeText(carrierParcel);

    if (normOrder == normParcel) return true;
    if (normOrder.contains(normParcel) || normParcel.contains(normOrder)) return true;

    // Common synonyms
    if ((normOrder.contains('SPX') || normOrder.contains('SHOPEE')) &&
        (normParcel.contains('SPX') || normParcel.contains('SHOPEE'))) {
      return true;
    }
    if ((normOrder.contains('GHN') || normOrder.contains('GIAOHANGNHANH')) &&
        (normParcel.contains('GHN') || normParcel.contains('GIAOHANGNHANH'))) {
      return true;
    }
    if ((normOrder.contains('JT') || normOrder.contains('JNT') || normOrder.contains('J&T')) &&
        (normParcel.contains('JT') || normParcel.contains('JNT') || normParcel.contains('J&T'))) {
      return true;
    }
    if ((normOrder.contains('VTP') || normOrder.contains('VIETTEL')) &&
        (normParcel.contains('VTP') || normParcel.contains('VIETTEL'))) {
      return true;
    }
    if ((normOrder.contains('GHTK') || normOrder.contains('TIETKIEM')) &&
        (normParcel.contains('GHTK') || normParcel.contains('TIETKIEM'))) {
      return true;
    }
    if (normOrder.contains('NINJA') && normParcel.contains('NINJA')) {
      return true;
    }
    if (normOrder.contains('BEST') && normParcel.contains('BEST')) {
      return true;
    }

    return false;
  }

  /// Evaluates an individual order against scanned parcel data.
  /// Produces a detailed list of [FieldComparison] and match metrics.
  static ParcelMatchResult evaluateOrder(ParcelOrder order, ScannedParcelData parcel) {
    final comparisons = <FieldComparison>[];
    var matchCount = 0;
    var contradictionCount = 0;
    var trackingMatches = false;
    var isPrepaidCodAlert = false;

    // 1. Tracking code comparison
    final normOrderTracking = normalizeText(order.trackingCode);
    final normParcelTracking = normalizeText(parcel.trackingCode);

    if (normParcelTracking.isNotEmpty) {
      if (normOrderTracking == normParcelTracking) {
        trackingMatches = true;
        comparisons.add(FieldComparison(
          fieldKey: 'trackingCode',
          fieldLabel: 'Mã vận đơn',
          orderValue: order.trackingCode,
          parcelValue: parcel.trackingCode,
          status: FieldMatchStatus.match,
        ));
      } else {
        contradictionCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'trackingCode',
          fieldLabel: 'Mã vận đơn',
          orderValue: order.trackingCode,
          parcelValue: parcel.trackingCode,
          status: FieldMatchStatus.mismatch,
          isContradiction: true,
          note: 'Mã vận đơn không khớp',
        ));
      }
    } else {
      comparisons.add(FieldComparison(
        fieldKey: 'trackingCode',
        fieldLabel: 'Mã vận đơn',
        orderValue: order.trackingCode,
        parcelValue: null,
        status: FieldMatchStatus.unreadable,
        note: 'Không quét được mã vận đơn trên kiện',
      ));
    }

    // 2. Carrier comparison
    if (parcel.carrier != null && parcel.carrier!.isNotEmpty) {
      if (carrierMatches(order.carrier, parcel.carrier)) {
        matchCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'carrier',
          fieldLabel: 'Đơn vị vận chuyển',
          orderValue: order.carrier,
          parcelValue: parcel.carrier,
          status: FieldMatchStatus.match,
        ));
      } else {
        contradictionCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'carrier',
          fieldLabel: 'Đơn vị vận chuyển',
          orderValue: order.carrier,
          parcelValue: parcel.carrier,
          status: FieldMatchStatus.mismatch,
          isContradiction: true,
        ));
      }
    } else {
      comparisons.add(FieldComparison(
        fieldKey: 'carrier',
        fieldLabel: 'Đơn vị vận chuyển',
        orderValue: order.carrier,
        parcelValue: null,
        status: FieldMatchStatus.unreadable,
      ));
    }

    // 3. Recipient Name comparison
    if (parcel.recipientName != null && parcel.recipientName!.isNotEmpty) {
      if (nameMatches(order.recipientName, parcel.recipientName)) {
        matchCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'recipientName',
          fieldLabel: 'Người nhận',
          orderValue: order.recipientName,
          parcelValue: parcel.recipientName,
          status: FieldMatchStatus.match,
        ));
      } else {
        contradictionCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'recipientName',
          fieldLabel: 'Người nhận',
          orderValue: order.recipientName,
          parcelValue: parcel.recipientName,
          status: FieldMatchStatus.mismatch,
          isContradiction: true,
        ));
      }
    } else {
      comparisons.add(FieldComparison(
        fieldKey: 'recipientName',
        fieldLabel: 'Người nhận',
        orderValue: order.recipientName,
        parcelValue: null,
        status: FieldMatchStatus.unreadable,
      ));
    }

    // 4. Recipient Phone comparison
    if (parcel.recipientPhone != null && parcel.recipientPhone!.isNotEmpty) {
      if (phoneMatches(order.recipientPhone, parcel.recipientPhone)) {
        matchCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'recipientPhone',
          fieldLabel: 'Số điện thoại',
          orderValue: order.recipientPhone,
          parcelValue: parcel.recipientPhone,
          status: FieldMatchStatus.match,
        ));
      } else {
        contradictionCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'recipientPhone',
          fieldLabel: 'Số điện thoại',
          orderValue: order.recipientPhone,
          parcelValue: parcel.recipientPhone,
          status: FieldMatchStatus.mismatch,
          isContradiction: true,
        ));
      }
    } else {
      comparisons.add(FieldComparison(
        fieldKey: 'recipientPhone',
        fieldLabel: 'Số điện thoại',
        orderValue: order.recipientPhone,
        parcelValue: null,
        status: FieldMatchStatus.unreadable,
      ));
    }

    // 5. Shop / Sender comparison
    if (parcel.shopName != null && parcel.shopName!.isNotEmpty) {
      if (shopMatches(order.shopName, parcel.shopName)) {
        matchCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'shopName',
          fieldLabel: 'Người gửi / Shop',
          orderValue: order.shopName,
          parcelValue: parcel.shopName,
          status: FieldMatchStatus.match,
        ));
      } else {
        contradictionCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'shopName',
          fieldLabel: 'Người gửi / Shop',
          orderValue: order.shopName,
          parcelValue: parcel.shopName,
          status: FieldMatchStatus.mismatch,
          isContradiction: true,
        ));
      }
    } else {
      comparisons.add(FieldComparison(
        fieldKey: 'shopName',
        fieldLabel: 'Người gửi / Shop',
        orderValue: order.shopName,
        parcelValue: null,
        status: FieldMatchStatus.unreadable,
      ));
    }

    // 6. Recipient Address comparison
    if (parcel.recipientAddress != null && parcel.recipientAddress!.isNotEmpty) {
      final sim = fuzzySimilarity(order.recipientAddress ?? '', parcel.recipientAddress!);
      if (sim >= 0.6) {
        matchCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'recipientAddress',
          fieldLabel: 'Địa chỉ',
          orderValue: order.recipientAddress,
          parcelValue: parcel.recipientAddress,
          status: FieldMatchStatus.match,
        ));
      } else {
        contradictionCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'recipientAddress',
          fieldLabel: 'Địa chỉ',
          orderValue: order.recipientAddress,
          parcelValue: parcel.recipientAddress,
          status: FieldMatchStatus.mismatch,
          isContradiction: true,
        ));
      }
    } else {
      comparisons.add(FieldComparison(
        fieldKey: 'recipientAddress',
        fieldLabel: 'Địa chỉ',
        orderValue: order.recipientAddress,
        parcelValue: null,
        status: FieldMatchStatus.unreadable,
      ));
    }

    // 7. Amount to pay / COD check
    if (parcel.amountToPay != null) {
      final parcelCod = parcel.amountToPay!;
      final orderIsPrepaid = order.isPrepaid;

      if (orderIsPrepaid && parcelCod > 0) {
        // High risk scam! Prepaid order but parcel requests COD
        isPrepaidCodAlert = true;
        contradictionCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'amountToPay',
          fieldLabel: 'Tiền thu (COD)',
          orderValue: 'Đã thanh toán (0₫)',
          parcelValue: '$parcelCod₫',
          status: FieldMatchStatus.mismatch,
          isContradiction: true,
          note: 'Cảnh báo: Đơn đã thanh toán nhưng kiện hàng yêu cầu thu tiền COD!',
        ));
      } else if (!orderIsPrepaid && parcelCod == order.amountToPay) {
        matchCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'amountToPay',
          fieldLabel: 'Tiền thu (COD)',
          orderValue: '${order.amountToPay}₫',
          parcelValue: '$parcelCod₫',
          status: FieldMatchStatus.match,
        ));
      } else if (orderIsPrepaid && parcelCod == 0) {
        matchCount++;
        comparisons.add(const FieldComparison(
          fieldKey: 'amountToPay',
          fieldLabel: 'Tiền thu (COD)',
          orderValue: 'Đã thanh toán (0₫)',
          parcelValue: '0₫',
          status: FieldMatchStatus.match,
        ));
      } else {
        contradictionCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'amountToPay',
          fieldLabel: 'Tiền thu (COD)',
          orderValue: '${order.amountToPay}₫',
          parcelValue: '$parcelCod₫',
          status: FieldMatchStatus.mismatch,
          isContradiction: true,
        ));
      }
    } else {
      comparisons.add(FieldComparison(
        fieldKey: 'amountToPay',
        fieldLabel: 'Tiền thu (COD)',
        orderValue: order.isPrepaid ? 'Đã thanh toán (0₫)' : '${order.amountToPay}₫',
        parcelValue: null,
        status: FieldMatchStatus.unreadable,
      ));
    }

    // 8. Order ID check (if present on parcel)
    if (parcel.orderId != null && parcel.orderId!.isNotEmpty && order.orderId != null && order.orderId!.isNotEmpty) {
      final normOrderId = normalizeText(order.orderId);
      final normParcelOrderId = normalizeText(parcel.orderId);
      if (normOrderId == normParcelOrderId) {
        matchCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'orderId',
          fieldLabel: 'Mã đơn hàng',
          orderValue: order.orderId,
          parcelValue: parcel.orderId,
          status: FieldMatchStatus.match,
        ));
      } else {
        contradictionCount++;
        comparisons.add(FieldComparison(
          fieldKey: 'orderId',
          fieldLabel: 'Mã đơn hàng',
          orderValue: order.orderId,
          parcelValue: parcel.orderId,
          status: FieldMatchStatus.mismatch,
          isContradiction: true,
        ));
      }
    }

    // Determine verdict according to P5 rules:
    // KHỚP: tracking code equal AND at least 2 other fields match AND none contradicts
    // CẦN XEM LẠI: tracking equal but a field contradicts or could not be read (matchCount < 2),
    //              OR no tracking read but 3 or more other fields match one single order.
    // KHÔNG KHỚP: nothing matches.
    ParcelVerdictStatus verdict;
    String? advisory;

    if (trackingMatches && matchCount >= 2 && contradictionCount == 0 && !isPrepaidCodAlert) {
      verdict = ParcelVerdictStatus.match;
    } else if (trackingMatches) {
      verdict = ParcelVerdictStatus.reviewNeeded;
      if (isPrepaidCodAlert) {
        advisory = prepaidCodAlertText;
      }
    } else if (normParcelTracking.isEmpty && matchCount >= 3 && (contradictionCount == 0 || (contradictionCount == 1 && isPrepaidCodAlert))) {
      verdict = ParcelVerdictStatus.reviewNeeded;
      if (isPrepaidCodAlert) {
        advisory = prepaidCodAlertText;
      }
    } else {
      verdict = ParcelVerdictStatus.mismatch;
      advisory = scamWarningText;
    }

    return ParcelMatchResult(
      verdict: verdict,
      matchedOrder: order,
      comparisons: comparisons,
      isPrepaidCodAlert: isPrepaidCodAlert,
      advisoryText: advisory,
    );
  }

  /// Evaluates scanned parcel data against a collection of pending orders.
  /// Identifies best matching order, detects ties, and computes verdict.
  static ParcelMatchResult matchAgainstOrders(List<ParcelOrder> pendingOrders, ScannedParcelData parcel) {
    if (pendingOrders.isEmpty) {
      return const ParcelMatchResult(
        verdict: ParcelVerdictStatus.mismatch,
        advisoryText: scamWarningText,
      );
    }

    // Evaluate each pending order
    final results = pendingOrders.map((order) => evaluateOrder(order, parcel)).toList();

    // 1. Look for definitive KHỚP results
    final matchResults = results.where((r) => r.verdict == ParcelVerdictStatus.match).toList();
    if (matchResults.length == 1) {
      return matchResults.first;
    } else if (matchResults.length > 1) {
      // Tie between multiple matching orders!
      return ParcelMatchResult(
        verdict: ParcelVerdictStatus.reviewNeeded,
        tiedOrders: matchResults.map((r) => r.matchedOrder!).toList(),
        comparisons: matchResults.first.comparisons,
        advisoryText: 'Có nhiều đơn hàng cùng khớp với kiện này. Vui lòng chọn đơn bạn muốn nhận.',
      );
    }

    // 2. Look for CẦN XEM LẠI results
    final reviewResults = results.where((r) => r.verdict == ParcelVerdictStatus.reviewNeeded).toList();
    if (reviewResults.length == 1) {
      return reviewResults.first;
    } else if (reviewResults.length > 1) {
      // Rank by fewest contradictions and highest match count
      reviewResults.sort((a, b) {
        final aMatches = a.comparisons.where((c) => c.status == FieldMatchStatus.match).length;
        final bMatches = b.comparisons.where((c) => c.status == FieldMatchStatus.match).length;
        return bMatches.compareTo(aMatches);
      });

      return ParcelMatchResult(
        verdict: ParcelVerdictStatus.reviewNeeded,
        matchedOrder: reviewResults.first.matchedOrder,
        tiedOrders: reviewResults.map((r) => r.matchedOrder!).toList(),
        comparisons: reviewResults.first.comparisons,
        isPrepaidCodAlert: reviewResults.any((r) => r.isPrepaidCodAlert),
        advisoryText: reviewResults.any((r) => r.isPrepaidCodAlert)
            ? prepaidCodAlertText
            : (reviewResults.first.advisoryText ?? 'Vui lòng kiểm tra lại thông tin đơn hàng.'),
      );
    }

    // 3. Fallback: Check if any candidate flagged isPrepaidCodAlert
    final prepaidAlertMatches = results.where((r) => r.isPrepaidCodAlert).toList();
    if (prepaidAlertMatches.isNotEmpty) {
      prepaidAlertMatches.sort((a, b) {
        final aMatches = a.comparisons.where((c) => c.status == FieldMatchStatus.match).length;
        final bMatches = b.comparisons.where((c) => c.status == FieldMatchStatus.match).length;
        return bMatches.compareTo(aMatches);
      });
      final bestAlert = prepaidAlertMatches.first;
      return ParcelMatchResult(
        verdict: ParcelVerdictStatus.mismatch,
        matchedOrder: bestAlert.matchedOrder,
        comparisons: bestAlert.comparisons,
        isPrepaidCodAlert: true,
        advisoryText: bestAlert.advisoryText ?? scamWarningText,
      );
    }

    // 4. Fallback: KHÔNG KHỚP
    return const ParcelMatchResult(
      verdict: ParcelVerdictStatus.mismatch,
      advisoryText: scamWarningText,
    );
  }
}
