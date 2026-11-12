import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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

    const localizationsDelegates = [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ];
    const supportedLocales = [
      Locale('vi', 'VN'),
      Locale('en', 'US'),
    ];

    if (firebaseInitError != null) {
      return MaterialApp(
        title: 'Locket Note',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        locale: const Locale('vi', 'VN'),
        localizationsDelegates: localizationsDelegates,
        supportedLocales: supportedLocales,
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
      locale: const Locale('vi', 'VN'),
      localizationsDelegates: localizationsDelegates,
      supportedLocales: supportedLocales,
      routerConfig: router,
    );
  }
}
