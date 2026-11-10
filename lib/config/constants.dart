class AppConstants {
  static const String appName = 'Locket Note';

  // Categories fixed list (Part 2.12 d)
  static const List<String> categories = [
    'Ăn uống',
    'Đi lại',
    'Mua sắm',
    'Hóa đơn',
    'Sức khỏe',
    'Khác',
  ];

  static const String defaultCategory = 'Khác';

  // Constraints
  static const int maxTitleLength = 100;
  static const int maxNoteLength = 500;
  static const int maxAmountVnd = 999999999;
  static const int minAmountVnd = 1;

  // Sync constants
  static const int maxSyncBatchSize = 5;
  static const int maxRetryAttempts = 5;
  static const Duration uploadTimeout = Duration(seconds: 30);
  static const Duration firestoreTimeout = Duration(seconds: 15);
  static const Duration locationTimeout = Duration(seconds: 8);

  // Pagination
  static const int itemsPerPage = 50;

  // imgBB endpoint
  static const String imgbbUploadUrl = 'https://api.imgbb.com/1/upload';
}

