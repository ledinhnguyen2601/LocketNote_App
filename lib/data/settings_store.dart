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

      state = AppSettings(
        themeMode: themeMode,
        monthlyBudgetVnd: monthlyBudget,
        photoQuality: PhotoQuality.fromString(photoQualityStr),
        syncOverWifi: syncOverWifi,
        syncOverMobileData: syncOverMobileData,
        lastSyncAt: lastSyncAt,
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
}

final settingsProvider = NotifierProvider<SettingsStore, AppSettings>(SettingsStore.new);
