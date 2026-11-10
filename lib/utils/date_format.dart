import 'package:intl/intl.dart';

class AppDateFormat {
  static final DateFormat _dateTimeFormat = DateFormat('dd/MM/yyyy · HH:mm');
  static final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');
  static final DateFormat _timeFormat = DateFormat('HH:mm');
  static final DateFormat _monthYearFormat = DateFormat('MM/yyyy');

  /// Formats UTC epoch milliseconds into local date-time string: "dd/MM/yyyy · HH:mm"
  static String formatDateTime(int utcMs) {
    final localDateTime = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true).toLocal();
    return _dateTimeFormat.format(localDateTime);
  }

  /// Formats UTC epoch milliseconds into local date string: "dd/MM/yyyy"
  static String formatDate(int utcMs) {
    final localDateTime = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true).toLocal();
    return _dateFormat.format(localDateTime);
  }

  /// Formats UTC epoch milliseconds into local time string: "HH:mm"
  static String formatTime(int utcMs) {
    final localDateTime = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true).toLocal();
    return _timeFormat.format(localDateTime);
  }

  /// Formats Month and Year: "11/2026"
  static String formatMonthYear(DateTime dateTime) {
    return _monthYearFormat.format(dateTime);
  }

  /// Returns UTC ms timestamp for the beginning of the local month (e.g. 2026-11-01 00:00:00.000 local)
  static int startOfMonthUtc(int year, int month) {
    final startLocal = DateTime(year, month, 1, 0, 0, 0, 0);
    return startLocal.toUtc().millisecondsSinceEpoch;
  }

  /// Returns UTC ms timestamp for the end of the local month (e.g. 2026-11-30 23:59:59.999 local)
  static int endOfMonthUtc(int year, int month) {
    final nextMonthLocal = DateTime(year, month + 1, 1, 0, 0, 0, 0);
    final endLocal = nextMonthLocal.subtract(const Duration(milliseconds: 1));
    return endLocal.toUtc().millisecondsSinceEpoch;
  }

  /// Returns UTC ms timestamp for the beginning of today in local time
  static int startOfTodayUtc() {
    final now = DateTime.now();
    final startTodayLocal = DateTime(now.year, now.month, now.day, 0, 0, 0, 0);
    return startTodayLocal.toUtc().millisecondsSinceEpoch;
  }

  /// Returns UTC ms timestamp for the end of today in local time
  static int endOfTodayUtc() {
    final now = DateTime.now();
    final tomorrowLocal = DateTime(now.year, now.month, now.day + 1, 0, 0, 0, 0);
    final endTodayLocal = tomorrowLocal.subtract(const Duration(milliseconds: 1));
    return endTodayLocal.toUtc().millisecondsSinceEpoch;
  }
}

