# ROUND WEB-VERCEL-PWA (STRICT)

Goal: Make LocketNote_App compile and run smoothly as a Flutter Web PWA ready for Vercel deployment (so iPhone users can install it via Safari "Add to Home Screen" and share ledgers with Android), WITHOUT breaking or touching any existing Android mobile logic.

Branch: `web-vercel` (from tag `pre-web-vercel`).
`$env:FROZEN_UNLOCK`: `pubspec.yaml,pubspec.lock,web/**,lib/main.dart,lib/firebase_options.dart,lib/screens/today_screen.dart,lib/screens/camera_screen.dart,lib/services/background_sync.dart,vercel.json` (`lib/services/auth_service.dart` untouched per `[STRICT]` in `tools/frozen_paths.txt`).

## Tasks
- **W1**: `sqflite_common_ffi_web` in `pubspec.yaml`, `databaseFactory = databaseFactoryFfiWeb;` in `lib/main.dart` under `if (kIsWeb)`, `lib/firebase_options.dart` (`web` options for `qlds-v3`), `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)` when `kIsWeb`, `<meta name="google-signin-client_id" ...>` in `web/index.html`.
- **W2**: Guard `BackgroundSync.initialize()` behind `if (!kIsWeb)`, hide ML Kit utility tiles on `TodayScreen` when `kIsWeb`, add `image_picker` Web fallback in `CameraScreen` when `kIsWeb`.
- **W3**: Configure `web/manifest.json`, `web/index.html` iOS Safari standalone PWA meta tags, and `vercel.json` (SPA rewrites + COOP `same-origin-allow-popups`).
- **W4**: Add `test/unit/web_guard_test.dart` & `test/widget/web_today_test.dart`, run `flutter analyze`, `flutter test`, `flutter build web --release`, `tools\guard.ps1 -Tree`, update `REPORT.md`, commit on `web-vercel` (do not merge to `master`).

