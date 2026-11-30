import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'config/router.dart';
import 'data/settings_store.dart';
import 'screens/firebase_error_screen.dart';
import 'services/auth_service.dart';
import 'services/connectivity_service.dart';
import 'services/ledger_service.dart';
import 'services/sync_engine.dart';
import 'theme/app_theme.dart';
import 'theme/theme_provider.dart';

class LocketNoteApp extends ConsumerStatefulWidget {
  final String? firebaseInitError;

  const LocketNoteApp({
    super.key,
    this.firebaseInitError,
  });

  @override
  ConsumerState<LocketNoteApp> createState() => _LocketNoteAppState();
}

class _LocketNoteAppState extends ConsumerState<LocketNoteApp>
    with WidgetsBindingObserver {
  ProviderSubscription<AsyncValue<AppUser?>>? _authSub;
  ProviderSubscription<AsyncValue<bool>>? _onlineSub;
  StreamSubscription<void>? _ledgerChangesSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    if (widget.firebaseInitError == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final user = ref.read(authStateProvider).value;
        if (user != null) {
          ref.read(syncEngineProvider).startUserForegroundListeners(user.uid);
        }
      });

      _authSub = ref.listenManual<AsyncValue<AppUser?>>(
        authStateProvider,
        (previous, next) {
          final prevUid = previous?.value?.uid;
          final nextUser = next.value;
          if (nextUser != null && nextUser.uid != prevUid) {
            final engine = ref.read(syncEngineProvider);
            engine.startUserForegroundListeners(nextUser.uid);
            _triggerSync(nextUser);
          } else if (nextUser == null && prevUid != null) {
            ref.read(syncEngineProvider).stopForegroundListener();
          }
        },
      );

      _onlineSub = ref.listenManual<AsyncValue<bool>>(
        isOnlineProvider,
        (previous, next) {
          if (next.value == true && previous?.value != true) {
            final user = ref.read(authStateProvider).value;
            if (user != null) {
              ref.read(syncEngineProvider).restartUserForegroundListeners(user.uid);
              _triggerSync(user);
            }
          }
        },
      );

      _ledgerChangesSub = LedgerService.changes.listen((_) {
        if (!mounted) return;
        final user = ref.read(authStateProvider).value;
        if (user != null) {
          ref.read(syncEngineProvider).refreshUserForegroundListeners(user.uid);
        }
      });
    }
  }

  void _triggerSync(AppUser user) {
    final settings = ref.read(settingsProvider);
    ref.read(syncEngineProvider).syncNow(
          user: user,
          settings: settings,
          isManual: false,
          onSyncSuccess: (timestamp) {
            if (mounted) {
              ref.read(settingsProvider.notifier).setLastSyncAt(timestamp);
            }
          },
        );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.firebaseInitError != null) return;
    final user = ref.read(authStateProvider).value;
    if (state == AppLifecycleState.resumed) {
      if (user != null) {
        ref.read(syncEngineProvider).restartUserForegroundListeners(user.uid);
        _triggerSync(user);
      }
    } else if (state == AppLifecycleState.paused) {
      ref.read(syncEngineProvider).stopForegroundListener();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.close();
    _onlineSub?.close();
    _ledgerChangesSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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

    Widget wrapWithStatusBarStyle(BuildContext context, Widget? child) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final overlayStyle = (isDark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent);
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle,
        child: child ?? const SizedBox.shrink(),
      );
    }

    if (widget.firebaseInitError != null) {
      return MaterialApp(
        title: 'Locket Note',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        locale: const Locale('vi', 'VN'),
        localizationsDelegates: localizationsDelegates,
        supportedLocales: supportedLocales,
        builder: wrapWithStatusBarStyle,
        home: FirebaseInitErrorScreen(
          error: widget.firebaseInitError!,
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
      builder: wrapWithStatusBarStyle,
      routerConfig: router,
    );
  }
}
