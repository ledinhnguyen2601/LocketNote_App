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

  // Notification settings (Task B3)
  final bool notificationsEnabled;
  final bool dailyReminderEnabled;
  final int dailyReminderHour;
  final int dailyReminderMinute;
  final bool budgetAlertsEnabled;
  final bool syncAlertsEnabled;
  final bool monthEndReminderEnabled;
  final int lastBudgetAlertThreshold; // 0, 80, 100
  final String? lastBudgetAlertMonth; // e.g. "2026-11"
  final String? lastSyncFailureAlertDate; // e.g. "2026-11-13"

  // Phase C G11 optional switch (default OFF)
  final bool groupDeleteAlertEnabled;

  const AppSettings({
    this.themeMode = 'system',
    this.monthlyBudgetVnd = 10000000, // 10 million VND default
    this.photoQuality = PhotoQuality.balanced,
    this.syncOverWifi = true,
    this.syncOverMobileData = false,
    this.lastSyncAt,
    this.notificationsEnabled = true,
    this.dailyReminderEnabled = true,
    this.dailyReminderHour = 21,
    this.dailyReminderMinute = 0,
    this.budgetAlertsEnabled = true,
    this.syncAlertsEnabled = true,
    this.monthEndReminderEnabled = true,
    this.lastBudgetAlertThreshold = 0,
    this.lastBudgetAlertMonth,
    this.lastSyncFailureAlertDate,
    this.groupDeleteAlertEnabled = false,
  });

  AppSettings copyWith({
    String? themeMode,
    int? monthlyBudgetVnd,
    PhotoQuality? photoQuality,
    bool? syncOverWifi,
    bool? syncOverMobileData,
    int? lastSyncAt,
    bool? notificationsEnabled,
    bool? dailyReminderEnabled,
    int? dailyReminderHour,
    int? dailyReminderMinute,
    bool? budgetAlertsEnabled,
    bool? syncAlertsEnabled,
    bool? monthEndReminderEnabled,
    int? lastBudgetAlertThreshold,
    String? lastBudgetAlertMonth,
    String? lastSyncFailureAlertDate,
    bool? groupDeleteAlertEnabled,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      monthlyBudgetVnd: monthlyBudgetVnd ?? this.monthlyBudgetVnd,
      photoQuality: photoQuality ?? this.photoQuality,
      syncOverWifi: syncOverWifi ?? this.syncOverWifi,
      syncOverMobileData: syncOverMobileData ?? this.syncOverMobileData,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
      dailyReminderMinute: dailyReminderMinute ?? this.dailyReminderMinute,
      budgetAlertsEnabled: budgetAlertsEnabled ?? this.budgetAlertsEnabled,
      syncAlertsEnabled: syncAlertsEnabled ?? this.syncAlertsEnabled,
      monthEndReminderEnabled: monthEndReminderEnabled ?? this.monthEndReminderEnabled,
      lastBudgetAlertThreshold: lastBudgetAlertThreshold ?? this.lastBudgetAlertThreshold,
      lastBudgetAlertMonth: lastBudgetAlertMonth ?? this.lastBudgetAlertMonth,
      lastSyncFailureAlertDate: lastSyncFailureAlertDate ?? this.lastSyncFailureAlertDate,
      groupDeleteAlertEnabled: groupDeleteAlertEnabled ?? this.groupDeleteAlertEnabled,
    );
  }
}
