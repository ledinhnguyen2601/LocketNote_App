import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'config/router.dart';
import 'screens/firebase_error_screen.dart';
import 'theme/app_theme.dart';
import 'theme/theme_provider.dart';

class LocketNoteApp extends ConsumerWidget {
  final String? firebaseInitError;

  const LocketNoteApp({
    super.key,
    this.firebaseInitError,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    if (firebaseInitError != null) {
      return MaterialApp(
        title: 'Locket Note',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        home: FirebaseInitErrorScreen(
          error: firebaseInitError!,
        ),
      );
    }

    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Locket Note',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
