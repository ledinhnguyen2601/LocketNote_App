import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'app.dart';
import 'services/auth_service.dart';
import 'services/notification_service.dart';

String? firebaseInitError;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await NotificationService.instance.initialize();
  } catch (e) {
    debugPrint('NotificationService.initialize error: $e');
  }
  try {
    await Firebase.initializeApp();
    try {
      await AuthService.ensureGoogleSignInInitialized();
    } catch (e) {
      debugPrint('GoogleSignIn.initialize error: $e');
    }
  } catch (e, stack) {
    debugPrint('Firebase.initializeApp() failed: $e\n$stack');
    firebaseInitError = e.toString();
  }

  runApp(
    ProviderScope(
      child: LocketNoteApp(firebaseInitError: firebaseInitError),
    ),
  );
}
