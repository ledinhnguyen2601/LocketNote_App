import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';
import '../models/app_settings.dart';
import 'auth_service.dart';
import 'sync_engine.dart';

const String backgroundSyncTaskName = 'com.locketnote.periodic_sync';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    debugPrint('BackgroundSync: Starting periodic sync task: $taskName');
    try {
      final syncEngine = SyncEngine();
      final authService = AuthService();
      final user = authService.currentUser;

      if (user != null) {
        await syncEngine.syncNow(
          user: user,
          settings: const AppSettings(),
          isManual: false,
        );
      }
      return true;
    } catch (e) {
      debugPrint('BackgroundSync task error: $e');
      return false;
    }
  });
}

class BackgroundSync {
  /// Initializes Workmanager for periodic background sync (Part 3.5 & 5.6).
  static Future<void> initialize() async {
    if (kIsWeb) return;
    try {
      await Workmanager().initialize(callbackDispatcher);

      // Register periodic task every 6 hours, requiring network connection
      await Workmanager().registerPeriodicTask(
        'periodic-sync-id',
        backgroundSyncTaskName,
        frequency: const Duration(hours: 6),
        constraints: Constraints(
          networkType: NetworkType.connected,
        ),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } catch (e) {
      debugPrint('Workmanager init error (expected on non-Android desktop): $e');
    }
  }
}
