import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../widgets/confirm_dialog.dart';

class NotificationService {
  static final NotificationService instance = NotificationService._internal();

  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  static const String legacyChannelRemindersId = 'reminders';
  static const String legacyChannelAlertsId = 'alerts';

  static const String channelRemindersId = 'reminders_v2';
  static const String channelRemindersName = 'Nhắc nhở chi tiêu';
  static const String channelRemindersDesc = 'Nhắc nhở ghi chép chi tiêu hằng ngày và cuối tháng';

  static const String channelAlertsId = 'alerts_v2';
  static const String channelAlertsName = 'Cảnh báo chi tiêu & đồng bộ';
  static const String channelAlertsDesc = 'Cảnh báo hạn mức ngân sách và lỗi đồng bộ đám mây';

  static const String _prefNextDailyReminderMs = 'next_daily_reminder_ms';

  static const int idDailyReminder = 1001;
  static const int idMonthEndReminder = 1002;
  static const int idBudgetAlert80 = 2001;
  static const int idBudgetAlert100 = 2002;
  static const int idSyncFailureAlert = 3001;
  static const int idTestNotificationNow = 9001;
  static const int idTestNotificationOneMin = 9002;

  // Stream for handling notification taps
  final StreamController<String?> selectNotificationStream = StreamController<String?>.broadcast();

  bool _isInitialized = false;
  DateTime? _cachedNextDailyReminder;

  void _ensureTimezoneInitialized() {
    try {
      tz.getLocation('Asia/Ho_Chi_Minh');
    } catch (_) {
      tz.initializeTimeZones();
    }
    try {
      tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
    } catch (e) {
      debugPrint('[NOTIFICATION] Timezone init warning: $e');
    }
  }

  /// Pure helper computing the exact next fire time for N1 daily reminder.
  /// Fires today at [hour]:[minute] only if [hasExpenseToday] is false and
  /// today's target time is strictly after [now]; otherwise fires tomorrow.
  static tz.TZDateTime computeNextDailyReminderTime({
    required tz.TZDateTime now,
    required int hour,
    required int minute,
    required bool hasExpenseToday,
  }) {
    final todayTarget = tz.TZDateTime(
      now.location,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (!hasExpenseToday && todayTarget.isAfter(now)) {
      return todayTarget;
    }
    return tz.TZDateTime(
      now.location,
      now.year,
      now.month,
      now.day + 1,
      hour,
      minute,
    );
  }

  /// Initializes timezone and flutter_local_notifications (Task B3 & R4).
  Future<void> initialize({void Function(String?)? onSelectNotification}) async {
    if (_isInitialized) return;

    // 1. Initialize timezones with Asia/Ho_Chi_Minh
    _ensureTimezoneInitialized();

    // 2. Android initialization settings
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        final payload = response.payload;
        selectNotificationStream.add(payload);
        onSelectNotification?.call(payload);
      },
    );

    // 3. Recreate Android Notification Channels with high importance, sound & vibration (R4 b)
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.deleteNotificationChannel(legacyChannelRemindersId);
      await androidPlugin.deleteNotificationChannel(legacyChannelAlertsId);

      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          channelRemindersId,
          channelRemindersName,
          description: channelRemindersDesc,
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );

      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          channelAlertsId,
          channelAlertsName,
          description: channelAlertsDesc,
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );
    }

    _isInitialized = true;
    debugPrint('[NOTIFICATION] NotificationService initialized successfully.');
  }

  /// Asks POST_NOTIFICATIONS permission on Android 13+ with an explanation dialog first.
  Future<bool> requestPermissionWithExplanation(BuildContext context) async {
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) return false;

    // Show Vietnamese explanation dialog per Task B3 rule
    final userConfirmed = await ConfirmDialog.show(
      context,
      title: 'Bật thông báo nhắc nhở',
      message: 'Locket Note sẽ gửi thông báo nhắc bạn ghi chi tiêu mỗi tối và cảnh báo khi sắp chạm hạn mức ngân sách.',
      confirmText: 'Cho phép',
      cancelText: 'Để sau',
    );

    if (userConfirmed != true) return false;

    final granted = await androidPlugin.requestNotificationsPermission();
    return granted ?? false;
  }

  /// N1: Schedules exactly ONE pending daily reminder at the computed next fire time.
  /// If [hasExpenseToday] is true or the target time today has passed, schedules for tomorrow.
  Future<tz.TZDateTime> scheduleDailyReminder({
    required int hour,
    required int minute,
    required bool hasExpenseToday,
    tz.TZDateTime? nowOverride,
  }) async {
    _ensureTimezoneInitialized();
    await _plugin.cancel(idDailyReminder);

    final now = nowOverride ?? tz.TZDateTime.now(tz.local);
    final scheduledDate = computeNextDailyReminderTime(
      now: now,
      hour: hour,
      minute: minute,
      hasExpenseToday: hasExpenseToday,
    );

    const androidDetails = AndroidNotificationDetails(
      channelRemindersId,
      channelRemindersName,
      channelDescription: channelRemindersDesc,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );

    await _plugin.zonedSchedule(
      idDailyReminder,
      'Nhắc nhở chi tiêu',
      'Hôm nay bạn đã ghi chi tiêu chưa?',
      scheduledDate,
      const NotificationDetails(android: androidDetails),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      payload: 'route:/',
    );

    _cachedNextDailyReminder = scheduledDate;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefNextDailyReminderMs, scheduledDate.millisecondsSinceEpoch);
    } catch (_) {}

    debugPrint('[NOTIFICATION] Daily reminder scheduled at $scheduledDate (hasExpenseToday: $hasExpenseToday)');
    return scheduledDate;
  }

  /// Cancels daily reminder.
  Future<void> cancelDailyReminder() async {
    await _plugin.cancel(idDailyReminder);
    _cachedNextDailyReminder = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefNextDailyReminderMs);
    } catch (_) {}
    debugPrint('[NOTIFICATION] Daily reminder cancelled.');
  }

  /// Returns all pending notification requests from the OS plugin.
  Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    try {
      return await _plugin.pendingNotificationRequests();
    } catch (_) {
      return [];
    }
  }

  /// Reads the next scheduled daily reminder time if it is present in the real pending list.
  Future<DateTime?> getNextDailyReminderTime() async {
    final pending = await getPendingNotifications();
    final hasDailyPending = pending.any((p) => p.id == idDailyReminder);
    if (!hasDailyPending) return null;

    if (_cachedNextDailyReminder != null) {
      return _cachedNextDailyReminder!.toLocal();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final ms = prefs.getInt(_prefNextDailyReminderMs);
      if (ms != null) {
        return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toLocal();
      }
    } catch (_) {}
    return null;
  }

  /// R4 d: Sends an immediate high-priority audible test notification.
  Future<void> showTestNotificationNow() async {
    const androidDetails = AndroidNotificationDetails(
      channelRemindersId,
      channelRemindersName,
      channelDescription: channelRemindersDesc,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );
    await _plugin.show(
      idTestNotificationNow,
      'Thông báo thử Locket Note',
      'Kênh nhắc nhở đang hoạt động với âm thanh và rung.',
      const NotificationDetails(android: androidDetails),
      payload: 'route:/',
    );
  }

  /// R4 d: Schedules a test notification 1 minute from now.
  Future<tz.TZDateTime> scheduleTestInOneMinute({tz.TZDateTime? nowOverride}) async {
    _ensureTimezoneInitialized();
    await _plugin.cancel(idTestNotificationOneMin);
    final now = nowOverride ?? tz.TZDateTime.now(tz.local);
    final fireTime = now.add(const Duration(minutes: 1));

    const androidDetails = AndroidNotificationDetails(
      channelRemindersId,
      channelRemindersName,
      channelDescription: channelRemindersDesc,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );
    await _plugin.zonedSchedule(
      idTestNotificationOneMin,
      'Hẹn thử 1 phút - Locket Note',
      'Thông báo hẹn giờ đang hoạt động bình thường.',
      fireTime,
      const NotificationDetails(android: androidDetails),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      payload: 'route:/',
    );
    return fireTime;
  }

  /// N4: Schedules month-end reminder at 20:00 on the last day of the month.
  Future<void> scheduleMonthEndReminder({int hour = 20, int minute = 0}) async {
    _ensureTimezoneInitialized();
    await _plugin.cancel(idMonthEndReminder);

    final now = tz.TZDateTime.now(tz.local);
    final lastDay = DateTime(now.year, now.month + 1, 0).day;
    tz.TZDateTime scheduledDate = tz.TZDateTime(tz.local, now.year, now.month, lastDay, hour, minute);

    if (scheduledDate.isBefore(now)) {
      // If already passed this month, schedule for last day of next month
      final nextLastDay = DateTime(now.year, now.month + 2, 0).day;
      scheduledDate = tz.TZDateTime(tz.local, now.year, now.month + 1, nextLastDay, hour, minute);
    }

    const androidDetails = AndroidNotificationDetails(
      channelRemindersId,
      channelRemindersName,
      channelDescription: channelRemindersDesc,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );

    await _plugin.zonedSchedule(
      idMonthEndReminder,
      'Tổng kết tháng',
      'Hôm nay là ngày cuối tháng, hãy kiểm tra lại toàn bộ chi tiêu của bạn!',
      scheduledDate,
      const NotificationDetails(android: androidDetails),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      payload: 'route:/summary',
    );

    debugPrint('[NOTIFICATION] Month-end reminder scheduled for $scheduledDate');
  }

  /// N2: Checks budget threshold and displays alert when first crossing 80% or 100%.
  Future<int?> checkBudgetThreshold({
    required int monthTotalVnd,
    required int budgetVnd,
    required int lastAlertedThreshold, // 0, 80, 100
  }) async {
    if (budgetVnd <= 0) return null;

    if (monthTotalVnd >= budgetVnd && lastAlertedThreshold < 100) {
      await showBudgetAlert(
        title: 'Cảnh báo ngân sách!',
        body: 'Chi tiêu tháng này đã đạt 100% mức ngân sách đã đặt.',
        is100Percent: true,
      );
      return 100;
    } else if (monthTotalVnd >= (budgetVnd * 0.8) && lastAlertedThreshold < 80) {
      await showBudgetAlert(
        title: 'Cảnh báo ngân sách',
        body: 'Chi tiêu tháng này đã vượt 80% mức ngân sách đã đặt.',
        is100Percent: false,
      );
      return 80;
    }

    return null;
  }

  /// Displays immediate budget alert notification.
  Future<void> showBudgetAlert({
    required String title,
    required String body,
    required bool is100Percent,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      channelAlertsId,
      channelAlertsName,
      channelDescription: channelAlertsDesc,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );

    try {
      await _plugin.show(
        is100Percent ? idBudgetAlert100 : idBudgetAlert80,
        title,
        body,
        const NotificationDetails(android: androidDetails),
        payload: 'route:/summary',
      );
    } catch (e) {
      debugPrint('[NOTIFICATION] plugin.show error in budget alert: $e');
    }
  }

  /// N3: Sync failure notification: when a record failed 5 times, max 1 notification/day.
  Future<bool> checkAndShowSyncFailure({
    required int failedCount,
    required String todayDateStr, // e.g. "2026-11-13"
    required String? lastAlertDateStr,
    String? expenseTitle,
  }) async {
    if (failedCount < 5) return false;
    if (lastAlertDateStr == todayDateStr) return false; // Throttled: max 1 per day

    const androidDetails = AndroidNotificationDetails(
      channelAlertsId,
      channelAlertsName,
      channelDescription: channelAlertsDesc,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );

    final title = 'Đồng bộ gián đoạn';
    final body = (expenseTitle != null && expenseTitle.isNotEmpty)
        ? "Khoản chi '$expenseTitle' chưa thể tải lên sau 5 lần thử. Chạm để xem và thử lại."
        : 'Có khoản chi chưa thể tải lên sau 5 lần thử. Chạm để xem và thử lại.';

    try {
      await _plugin.show(
        idSyncFailureAlert,
        title,
        body,
        const NotificationDetails(android: androidDetails),
        payload: 'route:/sync',
      );
    } catch (e) {
      debugPrint('[NOTIFICATION] plugin.show error in sync failure alert: $e');
    }

    return true;
  }

  /// Cancels all scheduled and active notifications.
  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  /// Generates a deterministic notification ID for a given meter.
  static int notificationIdForMeter(String meterId) =>
      4000 + (meterId.hashCode.abs() % 5000);

  /// M8: Schedules monthly meter reading reminder on the 'reminders' channel.
  Future<void> scheduleMeterReminder({
    required String meterId,
    required String meterName,
    required int dayOfMonth,
    required int hour,
    required int minute,
  }) async {
    final notifId = notificationIdForMeter(meterId);
    await _plugin.cancel(notifId);

    final now = tz.TZDateTime.now(tz.local);
    final daysInCurrentMonth = DateTime(now.year, now.month + 1, 0).day;
    final clampedDay = dayOfMonth > daysInCurrentMonth ? daysInCurrentMonth : dayOfMonth;

    var scheduledDate = tz.TZDateTime(tz.local, now.year, now.month, clampedDay, hour, minute);
    if (scheduledDate.isBefore(now)) {
      final daysInNextMonth = DateTime(now.year, now.month + 2, 0).day;
      final nextClampedDay = dayOfMonth > daysInNextMonth ? daysInNextMonth : dayOfMonth;
      scheduledDate = tz.TZDateTime(tz.local, now.year, now.month + 1, nextClampedDay, hour, minute);
    }

    const androidDetails = AndroidNotificationDetails(
      channelRemindersId,
      channelRemindersName,
      channelDescription: channelRemindersDesc,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );

    final hh = hour.toString().padLeft(2, '0');
    final mm = minute.toString().padLeft(2, '0');

    try {
      await _plugin.zonedSchedule(
        notifId,
        'Nhắc chốt số: $meterName',
        'Đến ngày chốt số $meterName (ngày $dayOfMonth lúc $hh:$mm). Chạm để quét!',
        scheduledDate,
        const NotificationDetails(android: androidDetails),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
        payload: 'route:/meters/$meterId',
      );
      debugPrint('[NOTIFICATION] Scheduled meter reminder for $meterName at $scheduledDate (ID: $notifId)');
    } catch (e) {
      debugPrint('[NOTIFICATION] scheduleMeterReminder error: $e');
    }
  }

  /// Cancels monthly reminder for a given meter.
  Future<void> cancelMeterReminder(String meterId) async {
    final notifId = notificationIdForMeter(meterId);
    await _plugin.cancel(notifId);
    debugPrint('[NOTIFICATION] Cancelled meter reminder (ID: $notifId)');
  }
}
