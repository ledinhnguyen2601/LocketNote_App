import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late tz.Location vnLocation;

  setUpAll(() {
    tz.initializeTimeZones();
    vnLocation = tz.getLocation('Asia/Ho_Chi_Minh');
    tz.setLocalLocation(vnLocation);
  });

  group('N1 Next Daily Reminder Time Calculation (Asia/Ho_Chi_Minh)', () {
    test('Before reminder time and nothing logged today -> fires today', () {
      final now = tz.TZDateTime(vnLocation, 2026, 11, 29, 14, 0);
      final next = NotificationService.computeNextDailyReminderTime(
        now: now,
        hour: 20,
        minute: 0,
        hasExpenseToday: false,
      );
      expect(next, tz.TZDateTime(vnLocation, 2026, 11, 29, 20, 0));
    });

    test('After reminder time and nothing logged today -> fires tomorrow', () {
      final now = tz.TZDateTime(vnLocation, 2026, 11, 29, 21, 30);
      final next = NotificationService.computeNextDailyReminderTime(
        now: now,
        hour: 20,
        minute: 0,
        hasExpenseToday: false,
      );
      expect(next, tz.TZDateTime(vnLocation, 2026, 11, 30, 20, 0));
    });

    test('Before reminder time AND logged today -> schedules tomorrow (never loses tomorrow)', () {
      final now = tz.TZDateTime(vnLocation, 2026, 11, 29, 10, 0);
      final next = NotificationService.computeNextDailyReminderTime(
        now: now,
        hour: 20,
        minute: 0,
        hasExpenseToday: true,
      );
      expect(next, tz.TZDateTime(vnLocation, 2026, 11, 30, 20, 0));
    });

    test('App restart after logging today keeps tomorrow schedule', () {
      final afterRestart = tz.TZDateTime(vnLocation, 2026, 11, 29, 19, 45);
      final next = NotificationService.computeNextDailyReminderTime(
        now: afterRestart,
        hour: 20,
        minute: 0,
        hasExpenseToday: true,
      );
      expect(next, tz.TZDateTime(vnLocation, 2026, 11, 30, 20, 0));
    });

    test('Midnight and month-end rollover computes next day cleanly', () {
      // 23:59 on Nov 30 with reminder at 20:00 -> Dec 1 at 20:00
      final lateNight = tz.TZDateTime(vnLocation, 2026, 11, 30, 23, 59);
      expect(
        NotificationService.computeNextDailyReminderTime(
          now: lateNight,
          hour: 20,
          minute: 0,
          hasExpenseToday: false,
        ),
        tz.TZDateTime(vnLocation, 2026, 12, 1, 20, 0),
      );

      // 00:01 on Dec 1 with nothing logged -> Dec 1 at 20:00
      final justAfterMidnight = tz.TZDateTime(vnLocation, 2026, 12, 1, 0, 1);
      expect(
        NotificationService.computeNextDailyReminderTime(
          now: justAfterMidnight,
          hour: 20,
          minute: 0,
          hasExpenseToday: false,
        ),
        tz.TZDateTime(vnLocation, 2026, 12, 1, 20, 0),
      );
    });
  });

  group('Channels v2 & Single Pending Reminder Verification', () {
    test('Creates reminders_v2 & alerts_v2 with high importance, deletes old channels, and keeps 1 pending reminder', () async {
      SharedPreferences.setMockInitialValues({});

      const channel = MethodChannel('dexterous.com/flutter/local_notifications');
      final deletedChannels = <String>[];
      final createdChannels = <Map<dynamic, dynamic>>[];
      final pendingRequests = <Map<String, dynamic>>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        switch (call.method) {
          case 'initialize':
            return true;
          case 'deleteNotificationChannel':
            deletedChannels.add(call.arguments as String);
            return null;
          case 'createNotificationChannel':
            createdChannels.add(Map<dynamic, dynamic>.from(call.arguments as Map));
            return null;
          case 'cancel':
            final args = call.arguments;
            final id = args is int ? args : (args as Map)['id'] as int;
            pendingRequests.removeWhere((p) => p['id'] == id);
            return null;
          case 'zonedSchedule':
            final args = Map<String, dynamic>.from(call.arguments as Map);
            pendingRequests.removeWhere((p) => p['id'] == args['id']);
            pendingRequests.add({
              'id': args['id'],
              'title': args['title'],
              'body': args['body'],
              'payload': args['payload'],
            });
            return null;
          case 'pendingNotificationRequests':
            return pendingRequests;
          default:
            return null;
        }
      });

      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      AndroidFlutterLocalNotificationsPlugin.registerWith();
      final service = NotificationService.instance;
      await service.initialize();

      expect(NotificationService.channelRemindersId, 'reminders_v2');
      expect(NotificationService.channelAlertsId, 'alerts_v2');
      expect(deletedChannels, containsAll(['reminders', 'alerts']));

      final remChannel = createdChannels.firstWhere((c) => c['id'] == 'reminders_v2');
      final alertChannel = createdChannels.firstWhere((c) => c['id'] == 'alerts_v2');
      expect(remChannel['importance'], 4); // Importance.high
      expect(remChannel['playSound'], true);
      expect(remChannel['enableVibration'], true);
      expect(alertChannel['importance'], 4); // Importance.high
      expect(alertChannel['playSound'], true);
      expect(alertChannel['enableVibration'], true);

      // Schedule twice -> always always in future, and always exactly ONE pending daily reminder
      final futureBase = tz.TZDateTime.now(vnLocation).add(const Duration(days: 2));
      await service.scheduleDailyReminder(
        hour: 20,
        minute: 0,
        hasExpenseToday: false,
        nowOverride: tz.TZDateTime(vnLocation, futureBase.year, futureBase.month, futureBase.day, 10, 0),
      );
      await service.scheduleDailyReminder(
        hour: 21,
        minute: 15,
        hasExpenseToday: true,
        nowOverride: tz.TZDateTime(vnLocation, futureBase.year, futureBase.month, futureBase.day, 10, 5),
      );

      final pending = await service.getPendingNotifications();
      final dailyPending =
          pending.where((p) => p.id == NotificationService.idDailyReminder).toList();
      expect(dailyPending.length, 1);

      final nextTime = await service.getNextDailyReminderTime();
      expect(nextTime, isNotNull);
      expect(nextTime!.hour, 21);
      expect(nextTime.minute, 15);
    });
  });
}

