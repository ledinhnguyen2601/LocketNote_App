import 'package:flutter/foundation.dart';

/// Privacy utility (P2) to mask Personally Identifiable Information (PII)
/// such as recipient names, phone numbers, and addresses in logs and displays.
class PiiMasker {
  /// Masks a phone number to format: 098****321
  static String maskPhone(String? phone) {
    if (phone == null || phone.trim().isEmpty) return '';
    final cleaned = phone.trim();

    // If it is already masked (contains asterisks), return as is
    if (cleaned.contains('*')) {
      return cleaned;
    }

    // Only alphanumeric and digits
    final digits = cleaned.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= 8) {
      final prefix = digits.substring(0, 3);
      final suffix = digits.substring(digits.length - 3);
      final maskCount = digits.length - 6;
      return '$prefix${'*' * (maskCount > 0 ? maskCount : 4)}$suffix';
    } else if (digits.length >= 4) {
      final prefix = digits.substring(0, 1);
      final suffix = digits.substring(digits.length - 2);
      return '$prefix${'*' * (digits.length - 3)}$suffix';
    }
    return '***';
  }

  /// Masks a person's name: "Nguyễn Văn Anh" -> "N***** V** A**"
  static String maskName(String? name) {
    if (name == null || name.trim().isEmpty) return '';
    final parts = name.trim().split(RegExp(r'\s+'));
    final maskedParts = parts.map((part) {
      if (part.contains('*')) return part;
      if (part.isEmpty) return '';
      if (part.length == 1) return part;
      return '${part[0]}${'*' * (part.length - 1)}';
    });
    return maskedParts.join(' ');
  }

  /// Masks street / house number while retaining ward/district/city if possible.
  static String maskAddress(String? address) {
    if (address == null || address.trim().isEmpty) return '';
    final trimmed = address.trim();
    if (trimmed.contains('*')) return trimmed;

    // Mask numbers in the address to avoid leaking house / alley numbers
    var masked = trimmed.replaceAll(RegExp(r'\d+'), '***');

    // If there are comma-separated segments, mask the first segment (specific street/house)
    final segments = masked.split(',');
    if (segments.length > 1) {
      final firstSeg = segments[0].trim();
      final maskedFirst = firstSeg.split(RegExp(r'\s+')).map((w) {
        if (w.isEmpty || w == '***') return w;
        return '${w[0]}***';
      }).join(' ');
      segments[0] = maskedFirst;
      return segments.join(', ');
    }
    return masked;
  }

  /// Sanitizes text for console logging to prevent leaking PII into logcat.
  static String sanitizeForLog(String text) {
    // Mask phone number patterns (9 to 11 digits starting with 0 or +84)
    var sanitized = text.replaceAllMapped(
      RegExp(r'(\+?84|0)([3|5|7|8|9])([0-9]{7,8})'),
      (match) => '${match.group(1)}${match.group(2)}****${match.group(3)!.substring(match.group(3)!.length - 3)}',
    );
    return sanitized;
  }

  /// Safe logger that ensures PII is masked before printing.
  static void log(String message) {
    debugPrint(sanitizeForLog(message));
  }
}
