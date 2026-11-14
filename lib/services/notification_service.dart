import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../widgets/confirm_dialog.dart';

class NotificationService {
  static final NotificationService instance = NotificationService._internal();

  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  static const String channelRemindersId = 'reminders';
  static const String channelRemindersName = 'Nhắc nhở chi tiêu';
  static const String channelRemindersDesc = 'Nhắc nhở ghi chép chi tiêu hằng ngày và cuối tháng';

  static const String channelAlertsId = 'alerts';
  static const String channelAlertsName = 'Cảnh báo chi tiêu & đồng bộ';
  static const String channelAlertsDesc = 'Cảnh báo hạn mức ngân sách và lỗi đồng bộ đám mây';

  static const int idDailyReminder = 1001;
  static const int idMonthEndReminder = 1002;
  static const int idBudgetAlert80 = 2001;
  static const int idBudgetAlert100 = 2002;
  static const int idSyncFailureAlert = 3001;

  // Stream for handling notification taps
  final StreamController<String?> selectNotificationStream = StreamController<String?>.broadcast();

  bool _isInitialized = false;

  /// Initializes timezone and flutter_local_notifications (Task B3).
  Future<void> initialize({void Function(String?)? onSelectNotification}) async {
    if (_isInitialized) return;

    // 1. Initialize timezones with Asia/Ho_Chi_Minh
    try {
      tz.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
    } catch (e) {
      debugPrint('[NOTIFICATION] Timezone init warning: $e');
    }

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

    // 3. Create Android Notification Channels
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          channelRemindersId,
          channelRemindersName,
          description: channelRemindersDesc,
          importance: Importance.defaultImportance,
        ),
      );

      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          channelAlertsId,
          channelAlertsName,
          description: channelAlertsDesc,
          importance: Importance.high,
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

  /// N1: Schedules daily reminder at [hour]:[minute].
  /// If [hasExpenseToday] is true, schedules starting from tomorrow.
  Future<void> scheduleDailyReminder({
    required int hour,
    required int minute,
    required bool hasExpenseToday,
  }) async {
    await _plugin.cancel(idDailyReminder);

    final now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduledDate = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);

    if (hasExpenseToday || scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    const androidDetails = AndroidNotificationDetails(
      channelRemindersId,
      channelRemindersName,
      channelDescription: channelRemindersDesc,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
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
      matchDateTimeComponents: DateTimeComponents.time,
      payload: 'route:/',
    );

    debugPrint('[NOTIFICATION] Daily reminder scheduled at $scheduledDate (hasExpenseToday: $hasExpenseToday)');
  }

  /// Cancels daily reminder (e.g. when an expense is saved today).
  Future<void> cancelDailyReminder() async {
    await _plugin.cancel(idDailyReminder);
    debugPrint('[NOTIFICATION] Daily reminder cancelled for today.');
  }

  /// N4: Schedules month-end reminder at 20:00 on the last day of the month.
  Future<void> scheduleMonthEndReminder({int hour = 20, int minute = 0}) async {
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
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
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
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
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
