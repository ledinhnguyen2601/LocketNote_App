import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'app.dart';

String? firebaseInitError;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
    try {
      await GoogleSignIn.instance.initialize();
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
