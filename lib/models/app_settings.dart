enum PhotoQuality {
  saving, // 960px, quality 60
  balanced, // 1280px, quality 70
  high; // 1600px, quality 80

  static PhotoQuality fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'saving':
        return PhotoQuality.saving;
      case 'high':
        return PhotoQuality.high;
      case 'balanced':
      default:
        return PhotoQuality.balanced;
    }
  }

  int get maxDimension {
    switch (this) {
      case PhotoQuality.saving:
        return 960;
      case PhotoQuality.balanced:
        return 1280;
      case PhotoQuality.high:
        return 1600;
    }
  }

  int get jpegQuality {
    switch (this) {
      case PhotoQuality.saving:
        return 60;
      case PhotoQuality.balanced:
        return 70;
      case PhotoQuality.high:
        return 80;
    }
  }

  String get labelVi {
    switch (this) {
      case PhotoQuality.saving:
        return 'Tiết kiệm';
      case PhotoQuality.balanced:
        return 'Cân bằng';
      case PhotoQuality.high:
        return 'Cao';
    }
  }
}

class AppSettings {
  final String themeMode; // 'system' | 'light' | 'dark'
  final int monthlyBudgetVnd;
  final PhotoQuality photoQuality;
  final bool syncOverWifi; // default true
  final bool syncOverMobileData; // default false
  final int? lastSyncAt; // UTC ms

  const AppSettings({
    this.themeMode = 'system',
    this.monthlyBudgetVnd = 10000000, // 10 million VND default
    this.photoQuality = PhotoQuality.balanced,
    this.syncOverWifi = true,
    this.syncOverMobileData = false,
    this.lastSyncAt,
  });

  AppSettings copyWith({
    String? themeMode,
    int? monthlyBudgetVnd,
    PhotoQuality? photoQuality,
    bool? syncOverWifi,
    bool? syncOverMobileData,
    int? lastSyncAt,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      monthlyBudgetVnd: monthlyBudgetVnd ?? this.monthlyBudgetVnd,
      photoQuality: photoQuality ?? this.photoQuality,
      syncOverWifi: syncOverWifi ?? this.syncOverWifi,
      syncOverMobileData: syncOverMobileData ?? this.syncOverMobileData,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    );
  }
}
