import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'screens/widget_gallery_screen.dart';
import 'theme/app_theme.dart';
import 'theme/theme_provider.dart';

class LocketNoteApp extends ConsumerWidget {
  const LocketNoteApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: 'Locket Note',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: const WidgetGalleryScreen(),
    );
  }
}
