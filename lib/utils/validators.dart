import '../config/constants.dart';

class Validators {
  static String? validateTitle(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập tên món đồ';
    }
    if (value.trim().length > AppConstants.maxTitleLength) {
      return 'Tên món đồ không được vượt quá ${AppConstants.maxTitleLength} ký tự';
    }
    return null;
  }

  static String? validateAmount(int amount) {
    if (amount <= 0) {
      return 'Vui lòng nhập số tiền';
    }
    if (amount > AppConstants.maxAmountVnd) {
      return 'Số tiền tối đa là 999.999.999 ₫';
    }
    return null;
  }

  static String? validateNote(String? value) {
    if (value != null && value.trim().length > AppConstants.maxNoteLength) {
      return 'Ghi chú không được vượt quá ${AppConstants.maxNoteLength} ký tự';
    }
    return null;
  }

  static String? validateTakenAt(int takenAtUtcMs) {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final oneDayFuture = now + const Duration(days: 1).inMilliseconds;
    if (takenAtUtcMs > oneDayFuture) {
      return 'Ngày giờ không được vượt quá 1 ngày trong tương lai';
    }
    return null;
  }
}

