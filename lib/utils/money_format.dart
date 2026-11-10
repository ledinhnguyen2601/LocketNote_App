import 'package:intl/intl.dart';

class MoneyFormat {
  /// Formats an integer amount (VND) to Vietnamese formatted string with thousand dots and ₫ suffix.
  /// Example: 1250000 -> "1.250.000 ₫"
  static String format(int amountVnd) {
    // vi_VN uses dots for thousands separator and ₫ as symbol
    final formatted = NumberFormat('#,##0', 'vi_VN').format(amountVnd);
    return '$formatted ₫';
  }

  /// Formats integer amount with thousand dots only (without ₫ symbol).
  /// Example: 1250000 -> "1.250.000"
  static String formatWithoutSymbol(int amountVnd) {
    return NumberFormat('#,##0', 'vi_VN').format(amountVnd);
  }

  /// Parses digits from string, stripping dots, spaces, currency symbols.
  /// Returns 0 if empty or unparseable.
  static int parseDigits(String text) {
    final digitsOnly = text.replaceAll(RegExp(r'[^\d]'), '');
    if (digitsOnly.isEmpty) return 0;
    return int.tryParse(digitsOnly) ?? 0;
  }
}
