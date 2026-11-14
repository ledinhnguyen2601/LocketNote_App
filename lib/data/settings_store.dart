import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_settings.dart';

class SettingsStore extends Notifier<AppSettings> {
  static const String _keyThemeMode = 'app_theme_mode';
  static const String _keyMonthlyBudget = 'app_monthly_budget';
  static const String _keyPhotoQuality = 'app_photo_quality';
  static const String _keySyncOverWifi = 'app_sync_over_wifi';
  static const String _keySyncOverMobileData = 'app_sync_over_mobile_data';
  static const String _keyLastSyncAt = 'app_last_sync_at';

  // Notification keys (Task B3)
  static const String _keyNotificationsEnabled = 'app_notifications_enabled';
  static const String _keyDailyReminderEnabled = 'app_daily_reminder_enabled';
  static const String _keyDailyReminderHour = 'app_daily_reminder_hour';
  static const String _keyDailyReminderMinute = 'app_daily_reminder_minute';
  static const String _keyBudgetAlertsEnabled = 'app_budget_alerts_enabled';
  static const String _keySyncAlertsEnabled = 'app_sync_alerts_enabled';
  static const String _keyMonthEndReminderEnabled = 'app_month_end_reminder_enabled';
  static const String _keyLastBudgetAlertThreshold = 'app_last_budget_alert_threshold';
  static const String _keyLastBudgetAlertMonth = 'app_last_budget_alert_month';
  static const String _keyLastSyncFailureAlertDate = 'app_last_sync_failure_alert_date';
  static const String _keyGroupDeleteAlertEnabled = 'app_group_delete_alert_enabled';

  @override
  AppSettings build() {
    _loadSettings();
    return const AppSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final themeMode = prefs.getString(_keyThemeMode) ?? 'system';
      final monthlyBudget = prefs.getInt(_keyMonthlyBudget) ?? 10000000;
      final photoQualityStr = prefs.getString(_keyPhotoQuality) ?? 'balanced';

      bool syncOverWifi = prefs.getBool(_keySyncOverWifi) ?? true;
      bool syncOverMobileData;
      if (prefs.containsKey(_keySyncOverMobileData)) {
        syncOverMobileData = prefs.getBool(_keySyncOverMobileData) ?? false;
      } else if (prefs.containsKey('app_wifi_only_sync')) {
        // Migration: old wifi-only = true means mobile OFF (Part 1, Task T4)
        final oldWifiOnly = prefs.getBool('app_wifi_only_sync') ?? true;
        syncOverMobileData = !oldWifiOnly;
        await prefs.setBool(_keySyncOverMobileData, syncOverMobileData);
      } else {
        syncOverMobileData = false;
      }

      final lastSyncAt = prefs.getInt(_keyLastSyncAt);

      final notificationsEnabled = prefs.getBool(_keyNotificationsEnabled) ?? true;
      final dailyReminderEnabled = prefs.getBool(_keyDailyReminderEnabled) ?? true;
      final dailyReminderHour = prefs.getInt(_keyDailyReminderHour) ?? 21;
      final dailyReminderMinute = prefs.getInt(_keyDailyReminderMinute) ?? 0;
      final budgetAlertsEnabled = prefs.getBool(_keyBudgetAlertsEnabled) ?? true;
      final syncAlertsEnabled = prefs.getBool(_keySyncAlertsEnabled) ?? true;
      final monthEndReminderEnabled = prefs.getBool(_keyMonthEndReminderEnabled) ?? true;
      final lastBudgetAlertThreshold = prefs.getInt(_keyLastBudgetAlertThreshold) ?? 0;
      final lastBudgetAlertMonth = prefs.getString(_keyLastBudgetAlertMonth);
      final lastSyncFailureAlertDate = prefs.getString(_keyLastSyncFailureAlertDate);
      final groupDeleteAlertEnabled = prefs.getBool(_keyGroupDeleteAlertEnabled) ?? false;

      state = AppSettings(
        themeMode: themeMode,
        monthlyBudgetVnd: monthlyBudget,
        photoQuality: PhotoQuality.fromString(photoQualityStr),
        syncOverWifi: syncOverWifi,
        syncOverMobileData: syncOverMobileData,
        lastSyncAt: lastSyncAt,
        notificationsEnabled: notificationsEnabled,
        dailyReminderEnabled: dailyReminderEnabled,
        dailyReminderHour: dailyReminderHour,
        dailyReminderMinute: dailyReminderMinute,
        budgetAlertsEnabled: budgetAlertsEnabled,
        syncAlertsEnabled: syncAlertsEnabled,
        monthEndReminderEnabled: monthEndReminderEnabled,
        lastBudgetAlertThreshold: lastBudgetAlertThreshold,
        lastBudgetAlertMonth: lastBudgetAlertMonth,
        lastSyncFailureAlertDate: lastSyncFailureAlertDate,
        groupDeleteAlertEnabled: groupDeleteAlertEnabled,
      );
    } catch (_) {}
  }

  Future<void> setThemeMode(String mode) async {
    state = state.copyWith(themeMode: mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyThemeMode, mode);
  }

  Future<void> setMonthlyBudget(int budgetVnd) async {
    state = state.copyWith(monthlyBudgetVnd: budgetVnd);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyMonthlyBudget, budgetVnd);
  }

  Future<void> setPhotoQuality(PhotoQuality quality) async {
    state = state.copyWith(photoQuality: quality);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPhotoQuality, quality.name);
  }

  Future<void> setSyncOverWifi(bool enabled) async {
    state = state.copyWith(syncOverWifi: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keySyncOverWifi, enabled);
  }

  Future<void> setSyncOverMobileData(bool enabled) async {
    state = state.copyWith(syncOverMobileData: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keySyncOverMobileData, enabled);
  }

  Future<void> setLastSyncAt(int timestampUtcMs) async {
    state = state.copyWith(lastSyncAt: timestampUtcMs);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyLastSyncAt, timestampUtcMs);
  }

  // Notification actions (Task B3)
  Future<void> setNotificationsEnabled(bool enabled) async {
    state = state.copyWith(notificationsEnabled: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyNotificationsEnabled, enabled);
  }

  Future<void> setDailyReminderEnabled(bool enabled) async {
    state = state.copyWith(dailyReminderEnabled: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDailyReminderEnabled, enabled);
  }

  Future<void> setDailyReminderTime(int hour, int minute) async {
    state = state.copyWith(dailyReminderHour: hour, dailyReminderMinute: minute);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyDailyReminderHour, hour);
    await prefs.setInt(_keyDailyReminderMinute, minute);
  }

  Future<void> setBudgetAlertsEnabled(bool enabled) async {
    state = state.copyWith(budgetAlertsEnabled: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBudgetAlertsEnabled, enabled);
  }

  Future<void> setSyncAlertsEnabled(bool enabled) async {
    state = state.copyWith(syncAlertsEnabled: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keySyncAlertsEnabled, enabled);
  }

  Future<void> setMonthEndReminderEnabled(bool enabled) async {
    state = state.copyWith(monthEndReminderEnabled: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyMonthEndReminderEnabled, enabled);
  }

  Future<void> setGroupDeleteAlertEnabled(bool enabled) async {
    state = state.copyWith(groupDeleteAlertEnabled: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyGroupDeleteAlertEnabled, enabled);
  }

  Future<void> setLastBudgetAlert(int threshold, String month) async {
    state = state.copyWith(lastBudgetAlertThreshold: threshold, lastBudgetAlertMonth: month);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyLastBudgetAlertThreshold, threshold);
    await prefs.setString(_keyLastBudgetAlertMonth, month);
  }

  Future<void> setLastSyncFailureAlertDate(String dateStr) async {
    state = state.copyWith(lastSyncFailureAlertDate: dateStr);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLastSyncFailureAlertDate, dateStr);
  }
}

final settingsProvider = NotifierProvider<SettingsStore, AppSettings>(SettingsStore.new);
