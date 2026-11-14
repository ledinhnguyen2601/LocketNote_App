import 'package:locket_note/models/parcel_order.dart';
import 'package:locket_note/models/parcel_verdict.dart';
import 'package:locket_note/services/parcel_matcher.dart';

/// Pure Dart OCR and text parsing engine for Phase E.
/// Extracts expected order details from purchase screenshots
/// and shipping label details from physical parcels.
class ParcelOcrParser {
  /// Auto-detects delivery carrier name based on tracking code prefix or label text.
  static String detectCarrier(String? trackingCode, [String? textContext]) {
    final code = (trackingCode ?? '').trim().toUpperCase();
    final context = ParcelMatcher.normalizeText(textContext, stripPunctuationAndSpaces: false);

    // 1. If textContext explicitly mentions a known carrier by full name or acronym, prioritize it
    if (context.contains('SHOPEE EXPRESS') || context.contains('SPX EXPRESS') || context.contains('SPX')) {
      return 'Shopee Express';
    }
    if (context.contains('GIAO HANG NHANH') || context.contains('GHN')) {
      return 'GHN';
    }
    if (context.contains('J&T EXPRESS') || context.contains('J&T') || context.contains('JNT')) {
      return 'J&T Express';
    }
    if (context.contains('VIETTEL POST') || context.contains('VIETTELPOST') || context.contains('VTP')) {
      return 'Viettel Post';
    }
    if (context.contains('GIAO HANG TIET KIEM') || context.contains('GHTK')) {
      return 'GHTK';
    }
    if (context.contains('NINJA VAN') || context.contains('NINJAVAN')) {
      return 'Ninja Van';
    }
    if (context.contains('BEST EXPRESS') || context.contains('BESTEXPRESS')) {
      return 'Best Express';
    }

    // 2. Check tracking code prefixes
    if (code.startsWith('SPX') || code.startsWith('SPXVN')) {
      return 'Shopee Express';
    }
    if (code.startsWith('GHN')) {
      return 'GHN';
    }
    if (code.startsWith('JT') || code.startsWith('JNT') || code.startsWith('840')) {
      return 'J&T Express';
    }
    if (code.startsWith('VTP') || code.startsWith('VT')) {
      return 'Viettel Post';
    }
    if (code.startsWith('GHTK') || code.startsWith('S1') || code.startsWith('S2')) {
      return 'GHTK';
    }
    if (code.startsWith('NJV') || code.startsWith('NINJA')) {
      return 'Ninja Van';
    }
    if (code.startsWith('BST') || code.startsWith('BEST')) {
      return 'Best Express';
    }

    return 'Khác';
  }

  /// Parses monetary amounts from text in VND (integer).
  /// Handles "150.000", "150,000", "150000 đ", "0 đ", "Không thu tiền".
  static int? parseAmountVnd(String text) {
    // 1. Search for positive numeric amounts preceding or following currency symbols
    final patterns = [
      RegExp(r'(?:thu hộ|tiền thu người nhận|cod|tổng thanh toán|thành tiền|số tiền)[:\s]*([0-9.,]+)\s*(?:đ|vnd)?', caseSensitive: false),
      RegExp(r'([0-9]{1,3}(?:[.,][0-9]{3})+)\s*(?:đ|vnd)', caseSensitive: false),
      RegExp(r'([0-9]{4,9})\s*(?:đ|vnd)', caseSensitive: false),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final rawNum = match.group(1)!.replaceAll(RegExp(r'[^0-9]'), '');
        final val = int.tryParse(rawNum);
        if (val != null) {
          return val;
        }
      }
    }

    // 2. Check zero / prepaid indicators with word boundaries
    final zeroPattern = RegExp(
      r'(?:^|[\s:;,-])0\s*(?:đ|vnd)\b|không thu tiền|khong thu tien|đã thanh toán|da thanh toan',
      caseSensitive: false,
    );
    if (zeroPattern.hasMatch(text)) {
      return 0;
    }

    return null;
  }

  /// Extracts tracking code from barcode string, handling raw tracking codes or URLs.
  /// E.g. "https://spx.vn/track?billcode=SPXVN04123456789" -> "SPXVN04123456789".
  static String? extractTrackingFromBarcode(String barcodePayload) {
    final trimmed = barcodePayload.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      try {
        final uri = Uri.parse(trimmed);
        final billcode = uri.queryParameters['billcode'] ??
            uri.queryParameters['tracking_number'] ??
            uri.queryParameters['tracking_code'] ??
            uri.queryParameters['code'] ??
            uri.queryParameters['c'];
        if (billcode != null && billcode.isNotEmpty) {
          return billcode.trim().toUpperCase();
        }
        // Check last segment
        final lastSegment = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : null;
        if (lastSegment != null && lastSegment.length >= 8) {
          return lastSegment.trim().toUpperCase();
        }
      } catch (_) {
        // Fallback to regex
      }
    }

    // Direct tracking code
    final clean = trimmed.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (clean.length >= 6) {
      return clean;
    }

    return null;
  }

  /// Parses an e-commerce purchase screenshot (Shopee, Lazada, TikTok Shop, Tiki).
  static ParcelOrder parsePurchaseScreenshot(String rawText) {
    var tracking = '';
    var carrier = '';
    String? shopName;
    String? recipientName;
    String? recipientPhone;
    String? recipientAddress;
    var amountToPay = 0;
    var paymentType = 'prepaid';
    String? orderId;
    String? productNames;

    final lines = rawText.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

    // 1. Extract Tracking Code
    final trackingPattern = RegExp(r'(?:mã vận đơn|tracking code|so van don)[:\s]*([A-Z0-9]+)', caseSensitive: false);
    for (final line in lines) {
      final match = trackingPattern.firstMatch(line);
      if (match != null) {
        tracking = match.group(1)!.trim().toUpperCase();
        break;
      }
    }

    // Fallback: look for known carrier tracking pattern
    if (tracking.isEmpty) {
      final carrierCodePattern = RegExp(r'\b(SPXVN[0-9A-Z]+|GHN[0-9A-Z]+|VTP[0-9A-Z]+|JNT[0-9A-Z]+)\b', caseSensitive: false);
      for (final line in lines) {
        final match = carrierCodePattern.firstMatch(line);
        if (match != null) {
          tracking = match.group(1)!.trim().toUpperCase();
          break;
        }
      }
    }

    // 2. Extract Carrier
    carrier = detectCarrier(tracking, rawText);

    // 3. Extract Order ID
    final orderIdPattern = RegExp(r'(?:mã đơn hàng|mã đơn|order id|ma don hàng|ma don)[:\s]*([A-Z0-9]+)', caseSensitive: false);
    for (final line in lines) {
      final match = orderIdPattern.firstMatch(line);
      if (match != null) {
        orderId = match.group(1)!.trim().toUpperCase();
        break;
      }
    }

    // 4. Extract Phone Number
    final phonePattern = RegExp(r'(?:0|\+?84)([3|5|7|8|9][0-9*]{8})');
    for (final line in lines) {
      final match = phonePattern.firstMatch(line);
      if (match != null) {
        final raw = match.group(0)!;
        recipientPhone = raw.startsWith('+84') ? '0${raw.substring(3)}' : (raw.startsWith('84') ? '0${raw.substring(2)}' : raw);
        break;
      }
    }

    // 5. Extract Recipient Name & Address
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lower = line.toLowerCase();

      if (lower.contains('địa chỉ nhận hàng') || lower.contains('dia chi nhan hang') || lower.contains('người nhận:')) {
        // The following lines typically contain recipient name, phone, and address
        if (i + 1 < lines.length) {
          final candidate = lines[i + 1];
          // Check if candidate contains name and phone
          final phoneMatch = phonePattern.firstMatch(candidate);
          if (phoneMatch != null) {
            recipientPhone ??= phoneMatch.group(0);
            final nameCandidate = candidate.replaceAll(phoneMatch.group(0)!, '').replaceAll(RegExp(r'[^a-zA-ZÀ-ỹ\s]'), '').trim();
            if (nameCandidate.isNotEmpty) {
              recipientName ??= nameCandidate;
            }
          } else if (candidate.length < 40) {
            recipientName ??= candidate;
          }
        }
        if (i + 2 < lines.length) {
          final addrCandidate = lines[i + 2];
          if (addrCandidate.length > 10) {
            recipientAddress ??= addrCandidate;
          }
        }
      }
    }

    // 6. Extract Shop Name
    final shopPattern = RegExp(r'(?:tên shop|người gửi|cửa hàng|shop)[:\s]*([^\n]+)', caseSensitive: false);
    for (final line in lines) {
      final match = shopPattern.firstMatch(line);
      if (match != null) {
        shopName = match.group(1)!.trim();
        break;
      }
    }

    // 7. Extract Amount & Payment Type
    final parsedAmount = parseAmountVnd(rawText);
    if (parsedAmount != null) {
      amountToPay = parsedAmount;
    }

    final lowerText = rawText.toLowerCase();
    if (lowerText.contains('đã thanh toán') ||
        lowerText.contains('shopeepay') ||
        lowerText.contains('momo') ||
        lowerText.contains('zalopay') ||
        lowerText.contains('thẻ tín dụng') ||
        lowerText.contains('chuyển khoản') ||
        amountToPay == 0) {
      paymentType = 'prepaid';
    } else if (lowerText.contains('thanh toán khi nhận hàng') || lowerText.contains('cod') || lowerText.contains('thu hộ')) {
      paymentType = 'cod';
    }

    // 8. Extract Product Names (lines that represent item description)
    final ignoredHeaders = [
      'chi tiết đơn hàng',
      'chi tiet don hang',
      'trạng thái',
      'trang thai',
      'đơn vị vận chuyển',
      'địa chỉ nhận hàng',
      'thanh toán',
      'vận đơn',
      'tổng',
      'người bán',
      'phương thức',
    ];

    for (final line in lines) {
      final lower = line.toLowerCase();
      if (line.length > 8 &&
          !ignoredHeaders.any((h) => lower.contains(h)) &&
          !line.startsWith('Mã') &&
          !line.startsWith('SĐT') &&
          !line.startsWith('Tên Shop') &&
          !line.startsWith('Shop:') &&
          !phonePattern.hasMatch(line) &&
          !lower.contains('đường') &&
          !lower.contains('phường') &&
          !lower.contains('quận') &&
          !lower.contains('tp.')) {
        productNames ??= line;
        break;
      }
    }

    return ParcelOrder.create(
      trackingCode: tracking.isNotEmpty ? tracking : 'CHƯA_RÕ',
      carrier: carrier,
      shopName: shopName,
      recipientName: recipientName,
      recipientPhone: recipientPhone,
      recipientAddress: recipientAddress,
      amountToPay: amountToPay,
      paymentType: paymentType,
      orderId: orderId,
      productNames: productNames,
    );
  }

  /// Parses shipping label from scanned barcode(s) and OCR raw text.
  static ScannedParcelData parseShippingLabel({
    required List<String> barcodes,
    required String ocrText,
  }) {
    String? trackingCode;
    String? carrier;
    String? shopName;
    String? recipientName;
    String? recipientPhone;
    String? recipientAddress;
    int? amountToPay;
    String? orderId;

    // 1. Extract Tracking Code from Barcodes
    for (final code in barcodes) {
      final extracted = extractTrackingFromBarcode(code);
      if (extracted != null && extracted.isNotEmpty) {
        trackingCode = extracted;
        break;
      }
    }

    // Fallback: look for tracking code in OCR text
    if (trackingCode == null || trackingCode.isEmpty) {
      final trackingPattern = RegExp(r'(?:mã vận đơn|mã tra cứu|tracking)[:\s]*([A-Z0-9]+)', caseSensitive: false);
      final match = trackingPattern.firstMatch(ocrText);
      if (match != null) {
        trackingCode = match.group(1)!.trim().toUpperCase();
      } else {
        // Common prefix search
        final prefixPattern = RegExp(r'\b(SPXVN[0-9A-Z]+|GHN[0-9A-Z]+|VTP[0-9A-Z]+|JNT[0-9A-Z]+)\b', caseSensitive: false);
        final prefixMatch = prefixPattern.firstMatch(ocrText);
        if (prefixMatch != null) {
          trackingCode = prefixMatch.group(1)!.trim().toUpperCase();
        }
      }
    }

    // 2. Carrier Auto-Detection
    carrier = detectCarrier(trackingCode, ocrText);

    // 3. Extract COD Amount
    amountToPay = parseAmountVnd(ocrText);

    // 4. Extract Phone Number
    final phonePattern = RegExp(r'(?:0|\+?84)([3|5|7|8|9][0-9*]{8})');
    final phoneMatch = phonePattern.firstMatch(ocrText);
    if (phoneMatch != null) {
      final raw = phoneMatch.group(0)!;
      recipientPhone = raw.startsWith('+84') ? '0${raw.substring(3)}' : (raw.startsWith('84') ? '0${raw.substring(2)}' : raw);
    }

    // 5. Extract Recipient & Sender info
    final lines = ocrText.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lower = line.toLowerCase();

      // Recipient / Đến
      if (lower.startsWith('đến:') || lower.startsWith('người nhận:') || lower.startsWith('to:')) {
        final rest = line.substring(line.indexOf(':') + 1).trim();
        if (rest.isNotEmpty) {
          recipientName = rest;
        } else if (i + 1 < lines.length) {
          recipientName = lines[i + 1];
        }
      }

      // Sender / Từ
      if (lower.startsWith('từ:') || lower.startsWith('người gửi:') || lower.startsWith('from:')) {
        final rest = line.substring(line.indexOf(':') + 1).trim();
        if (rest.isNotEmpty) {
          shopName = rest;
        } else if (i + 1 < lines.length) {
          shopName = lines[i + 1];
        }
      }

      // Address indicators
      if (lower.contains('tp.') || lower.contains('quận') || lower.contains('huyện') || lower.contains('phường') || lower.contains('xã')) {
        recipientAddress ??= line;
      }
    }

    // 6. Extract Order ID if present
    final orderIdPattern = RegExp(r'(?:mã đơn|order id|mã shopee|mã đơn hàng)[:\s]*([A-Z0-9]+)', caseSensitive: false);
    final orderMatch = orderIdPattern.firstMatch(ocrText);
    if (orderMatch != null) {
      orderId = orderMatch.group(1)!.trim().toUpperCase();
    }

    return ScannedParcelData(
      trackingCode: trackingCode,
      carrier: carrier,
      shopName: shopName,
      recipientName: recipientName,
      recipientPhone: recipientPhone,
      recipientAddress: recipientAddress,
      amountToPay: amountToPay,
      orderId: orderId,
      rawText: ocrText,
      barcodes: barcodes,
    );
  }
}
