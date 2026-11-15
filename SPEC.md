You are building a complete mobile app called "Locket Note" with Flutter (Android first). You tend to forget details and to edit things you were not asked to touch, so the WORKING RULES in Part 0 are the highest priority and override everything else.

##########################################################
PART 0. WORKING RULES
##########################################################
0.1 Before doing anything else, create (or OVERWRITE if they already exist) these files in the project root (the current workspace folder, which is on drive D):
    - SPEC.md : copy this ENTIRE prompt (Parts 0 to 6) into it, verbatim. It is the single source of truth.
    - REPORT.md : the progress report (format in 0.4).
    Before starting EVERY step in Part 6, re-read SPEC.md and REPORT.md.
0.2 NEVER write long reports in the chat. All reporting goes to REPORT.md. In the chat, reply with at most 5 lines per step.
0.3 Scope discipline:
    - Work through the steps of Part 6 in order. Do only the current step.
    - Do not refactor, rename, reformat, or "improve" files from earlier steps unless fixing a bug you list in REPORT.md under "Fixes".
    - Do not add features, packages, or screens that are not in this spec. If you think something is missing, write it under "Suggestions" in REPORT.md instead of building it.
    - Do not change the folder structure defined in 5.1.
0.4 REPORT.md format. Keep a checklist at the top of all steps (S0 to S12) with [ ] / [x]. After each step append a section: step name, date/time, what was done, files created/changed, how I can test it, known issues. Also keep these sections at the bottom: "Environment setup" (every path used and the output of flutter doctor), "Manual steps for the user", "Assumptions".
0.5 Git: run "git init" at S0 if not initialized. After EVERY step run "git add -A" and "git commit -m 'Sx: <short name>'". Never rewrite history.
0.6 Never invent secrets. Firebase config files, the imgBB API key and SHA-1 keys will be provided by the user. Create placeholders, and list exactly what the user must do (with exact file paths) under "Manual steps for the user" in REPORT.md. Then continue with the rest of the work using stubs/mocks where needed so the app still compiles.
0.7 Do not stop between steps to ask me. Run all steps S0 to S12 in one go. Stop and ask ONLY if the work cannot continue at all. For any ambiguity make the most reasonable decision and write it under "Assumptions".
0.8 After each step run "flutter analyze". Fix every error and warning in the code you wrote. At the end the project must compile.
0.9 All user-visible text in the app is Vietnamese with full diacritics. Code, comments, variable names, commit messages are English.
0.10 DISK RULE (MANDATORY, overrides everything). Drive C is almost full. NOTHING may be downloaded, extracted, installed, cached or created on drive C.
    - Before EVERY download, extract, install, or command that writes files, check the target path. If it starts with "C:" (or is inside the user profile folder, AppData, or the default temp folder), stop and use the D: equivalent.
    - Fixed locations (the empty folders already exist): Flutter SDK = D:\dev\flutter ; Android SDK = D:\dev\android-sdk ; JDK = D:\dev\jdk ; Pub cache = D:\dev\pub-cache ; Gradle home = D:\dev\gradle-home. Put downloaded zip files in D:\dev\downloads (create it) and delete them after extracting. Create D:\dev\temp and use it as the temp folder for your own commands (set $env:TEMP and $env:TMP to D:\dev\temp inside each command session you run).
    - Set these USER-level environment variables with setx (never edit system files): PUB_CACHE=D:\dev\pub-cache, GRADLE_USER_HOME=D:\dev\gradle-home, ANDROID_HOME=D:\dev\android-sdk, ANDROID_SDK_ROOT=D:\dev\android-sdk, JAVA_HOME=D:\dev\jdk (path to the real JDK root), and append D:\dev\flutter\bin and the JDK bin folder to the user PATH. In the CURRENT terminal session also set them with $env:... so they apply immediately.
    - Do NOT install Android Studio, Android emulator, or system images (they are huge). Use only: Android command-line tools, platform-tools, ONE Android platform, matching build-tools. Testing will be done on a real phone via USB.
    - Never run "flutter create" or "flutter pub get" until PUB_CACHE and GRADLE_USER_HOME are set to D:.
    - If C:\src\flutter or any Flutter/SDK files exist on C:, do NOT delete them yourself; just list their exact paths in REPORT.md under "Manual steps for the user".
    - Some small writes to C: by Windows itself can be unavoidable. If so, list them in REPORT.md. Do not hide them.
0.11 VERSIONING RULE: the version in pubspec.yaml is MAJOR.MINOR.PATCH+BUILD. EVERY time you build an APK, the BUILD number must increase by 1 (Android needs this to allow installing over an older build). Bug fixes increase PATCH, new features increase MINOR. This round sets the version to 1.1.0+2.
0.12 HONESTY RULE: no fake success anywhere (no fake login, no fake toast, no placeholder "synced"). If something fails, show the real error text.
0.13 BASELINE AND FROZEN FILES. Build v1.1.2+4 is verified on a real phone (login, sync, offline save, watermark, date picker, settings).
 a) Find the git tag of v1.1.2+4 (git tag). If it does not exist, commit everything and create tag stable-v1.1.2+4. Call it BASELINE.
 b) Create tools\frozen_paths.txt with two lists. STRICT (never edit, in any phase): lib/services/auth_service.dart, lib/services/photo_pipeline.dart, lib/services/imgbb_service.dart, lib/services/connectivity_service.dart, lib/services/export_service.dart, lib/theme/**, and every test file that exists at BASELINE (tests may only be extended by adding NEW test files; never delete, skip or weaken an existing test). EXTEND-ONLY (edit only when the current task lists the file as ALLOWED, and then only by adding code or fixing the cited bug): lib/services/sync_engine.dart, firestore_service.dart, camera_service.dart, location_service.dart, background_sync.dart, lib/data/**, lib/config/router.dart, lib/app.dart, lib/main.dart, every existing screen and widget file, pubspec.yaml, android manifest and gradle files. New files are always allowed.
 c) Create tools\guard.ps1: lists files changed since BASELINE (git diff --name-only BASELINE) and fails if any STRICT file changed; for EXTEND-ONLY files it fails unless the environment variable FROZEN_UNLOCK (comma-separated paths or globs) covers the file. It prints a table of EXTEND-ONLY files touched. Also support a -Staged switch that checks staged files only.
 d) Install a git pre-commit hook that runs tools\guard.ps1 -Staged. Never use --no-verify. tools\release.ps1 must also run guard.ps1 and refuse to build if it fails.
 e) PROOF: temporarily stage a change to a STRICT file, show that the commit is blocked, then revert it. Record this in REPORT.md.
0.14 BRANCHES: do each phase on its own branch (phase-b). At the end, when flutter analyze and flutter test pass, merge into master with --no-ff and let release.ps1 tag it. If something fails, leave master untouched and say so.
0.15 NEW PACKAGES ALLOWED for the roadmap (add to SPEC 5.2, justify sizes in REPORT.md): flutter_local_notifications, timezone, image_picker, google_mlkit_text_recognition, google_mlkit_barcode_scanning. ML Kit runs on device and offline. Add them only in the phase that needs them (Phase B needs only flutter_local_notifications and timezone).
0.16 EVERY LATER PHASE starts by re-reading SPEC.md, its docs/SPEC_*.md file and the last REPORT.md section, then lists the ALLOWED frozen files it will touch before editing.

##########################################################
PART 1. PRODUCT OVERVIEW
##########################################################
Locket Note is a photo-based spending journal. When the user buys something, they take a photo of the item. The app burns a watermark (date, time, location) into the photo. The user then enters item name, price in VND, category and an optional note. At the end of the month the user views totals by day and by category and exports a CSV.
Core requirements:
- Works fully OFFLINE. Everything is saved to the local database first; sync happens later when internet is available.
- Photos are uploaded to imgBB; records are stored in Firebase Firestore.
- Low RAM usage, small storage footprint, stable (no crashes when offline, when GPS is slow, or when the app is killed mid-sync).
- Sign-in with Google (Firebase Auth). Each user only sees their own data.

##########################################################
PART 2. UI / UX DESIGN
##########################################################
2.1 Style: "liquid glass" (glassmorphism). Translucent frosted panels floating over a soft colorful gradient background, rounded and airy.
2.2 Themes: Light, Dark, and "Follow system". Implement with Flutter ThemeData + a ThemeExtension for the custom glass colors. Persist the choice.
2.3 Color tokens (Light / Dark):
    text primary #0F172A / #F8FAFC; text secondary #475569 / #CBD5E1; text tertiary #64748B / #94A3B8
    accent primary #2563EB / #5B9DFF; accent gradient #38BDF8 to #6366F1
    success #16A34A / #4ADE80; warning #D97706 / #FBBF24; danger #DC2626 / #F87171
    Background light: base #EAF4FF with soft blobs #7CC8FF, #B9A6FF, #FFC2E2. Background dark: base #0B1020 with blobs #1E6BFF (45%), #7A3CFF (40%), #00B8D9 (30%).
    Background must be a cheap gradient (RadialGradient/LinearGradient layers), NOT a real-time blurred image, to save GPU/RAM.
2.4 Glass panel recipe: fill white 14% (light) / white 8% (dark); backdrop blur sigma about 20; 1px border with a gradient from white 70% (top-left) to white 10% (bottom-right); soft shadow (y offset 8, blur 32). Radius: cards 24, buttons 16 to 20, chips fully rounded, bottom bar 32, bottom sheets top corners 32.
2.5 PERFORMANCE RULE for glass: use BackdropFilter only on a few large panels per screen (top bar, summary card, bottom tab bar, bottom sheets). List rows must NOT use BackdropFilter; use a plain semi-transparent fill instead. Wrap blurred areas in RepaintBoundary. If text contrast on a glass panel is below 4.5:1, raise the fill opacity.
2.6 Typography: font "Be Vietnam Pro" (bundle it locally in assets/fonts so it works offline; weights 400, 500, 600, 700; download the font files into the project, not into C:). Styles: Display 32/40 Bold; Title 24/32 SemiBold; Heading 18/26 SemiBold; Body 16/24; Caption 13/18; Overline 11/16 SemiBold uppercase; Money 20/28 Bold with tabular figures. Never go below 11. Side margins 20, spacing scale 4/8/12/16/20/24/32, touch targets at least 44x44.
2.7 Icons: Solar icon set style (outline/duotone). Use a lightweight icon package or bundled SVGs; do not add multiple icon packages.
2.8 Reusable widgets (lib/widgets): GlassCard, PrimaryButton (gradient, height 52), SecondaryButton (glass), GhostButton, GlassTextField (default, focused, error states), MoneyField (VND, thousand dots, suffix "₫"), CategoryChip, ExpenseTile, SyncBadge, OfflineBanner, FloatingGlassTabBar, SectionHeader, MonthPicker, EmptyState, ConfirmDialog, AppToast.
2.9 SyncBadge states and text: "Đã đồng bộ" (success, cloud-check), "Chờ đồng bộ" (warning, clock), "Đang đồng bộ" (accent, spinner), "Lỗi đồng bộ" (danger, alert).
2.10 OfflineBanner text: "Đang ngoại tuyến. Dữ liệu được lưu trên máy và sẽ tự đồng bộ khi có mạng."
2.11 Bottom tab bar (floating glass, width about 350, height 68, radius 32): 5 tabs: Hôm nay, Danh sách, Chụp (center, 64px circular accent-gradient button, slightly raised), Tổng kết, Cá nhân. "Hôm nay" shows today's items; "Danh sách" shows the whole month grouped by day.
2.12 Screens (each must support light and dark, loading, empty and error states):
 a) Đăng nhập: logo, title "Chào mừng bạn đến với Locket Note", subtitle "Chụp món đồ, ghi giá, cuối tháng tổng kết dễ dàng.", button "Tiếp tục với Google", note "Dữ liệu của bạn được lưu an toàn và đồng bộ tự động."
 b) Cấp quyền: explain camera and location, buttons "Cho phép" and "Để sau". If denied permanently, show a button "Mở cài đặt".
 c) Chụp ảnh: full-screen camera preview, top bar (close, flash toggle, switch camera, offline/sync indicator), live watermark preview at bottom-left (line 1 "dd/MM/yyyy · HH:mm", line 2 pin icon + address or coordinates), large shutter button (76px), gallery thumbnail of the last photo. No tab bar on this screen.
 d) Thêm khoản chi: back button, title "Thêm khoản chi", photo preview with watermark (radius 24, height 220) with a "Chụp lại" button, fields: "Tên món đồ", "Số tiền" (MoneyField), category chips (Ăn uống, Đi lại, Mua sắm, Hóa đơn, Sức khỏe, Khác), "Ngày giờ" (editable, auto-filled), "Địa điểm" (auto-filled, editable text), multiline "Ghi chú" with placeholder "Thêm ghi chú (không bắt buộc)". Sticky bottom button "Lưu khoản chi", and when offline the helper text "Sẽ tự đồng bộ khi có mạng". Validation error for empty price: "Vui lòng nhập số tiền". The screen must stay usable when the keyboard is open.
 e) Danh sách: greeting header, search bar, filter chips (Tất cả + categories), glass summary card "Chi tiêu tháng MM" with Display amount and a budget progress bar, list grouped by day with a SectionHeader (date + daily total), ExpenseTile rows (thumbnail 64px, name, time and category, price, SyncBadge), pull-to-refresh triggers a sync. Empty state: "Chưa có khoản chi nào" + button "Chụp món đồ đầu tiên".
 f) Chi tiết khoản chi: large photo with watermark, name, price, rows for Danh mục / Ngày giờ / Địa điểm / Ghi chú, SyncBadge, buttons "Sửa" and "Xóa" (delete shows ConfirmDialog "Xóa khoản chi này? Hành động này không thể hoàn tác."). Tapping the photo opens a full-screen zoomable view.
 g) Tổng kết tháng: MonthPicker, total Display amount, comparison with last month ("↑ 8% so với tháng trước"), donut chart by category with legend (amount + percent), bar chart by day, top 3 biggest expenses, button "Xuất file CSV". Draw charts with CustomPainter (do NOT add a heavy chart package).
 h) Cá nhân / Cài đặt: avatar, name, email; "Giao diện" (Sáng / Tối / Theo hệ thống); "Ngân sách tháng" (editable); "Đồng bộ" (last sync time, button "Đồng bộ ngay", toggle "Chỉ đồng bộ khi dùng Wi-Fi", opens the sync detail sheet); "Chất lượng ảnh" (Tiết kiệm / Cân bằng / Cao); "Đăng xuất".
 i) Chi tiết đồng bộ (bottom sheet): "N khoản đang chờ đồng bộ", per-item status, failed items show the error and a "Thử lại" button.
2.13 Navigation: use go_router (or Navigator 2 via one package only). Transitions 300ms ease-out. Remember scroll position of the list tab.

##########################################################
PART 3. HOW THE APP WORKS (MECHANISM)
##########################################################
3.1 Offline-first principle: the local SQLite database is the SOURCE OF TRUTH for the UI. The UI reads only from local storage. Firestore and imgBB are a sync target and a backup, never read directly by the UI (except the initial restore in 3.7).
3.2 Capture flow:
  1. User taps Chụp. Check camera permission, then location permission.
  2. Start camera preview at medium resolution (ResolutionPreset.medium or high max; not "max") to save RAM. Start a location request in the background (do not block the shutter): last known position first, then a fresh fix with a timeout of 8 seconds.
  3. On shutter: take the picture, then run the "photo pipeline" (3.3) inside an isolate/compute so the UI never freezes.
  4. Navigate to "Thêm khoản chi" with the processed local file path, takenAt, lat, lng, address.
3.3 Photo pipeline:
  1. Decode the captured image and resize so the long edge is at most 1280px (Tiết kiệm: 960, Cân bằng: 1280, Cao: 1600).
  2. Burn the watermark. IMPORTANT: draw the text with Flutter's dart:ui Canvas/TextPainter (it supports Vietnamese diacritics). Do NOT use the pure-Dart "image" package for drawing text, because its built-in fonts lack Vietnamese characters. Watermark: bottom-left, 2 lines, white text with a dark shadow, font size scaled to image width (about 3.2% of width), content line 1 "dd/MM/yyyy · HH:mm", line 2 the address, or "lat, lng" (4 decimals) if no address yet. If location is unavailable, line 2 is "Không có vị trí".
  3. Encode to JPEG (quality 70 for Cân bằng, 60 Tiết kiệm, 80 Cao) with flutter_image_compress. Strip EXIF GPS data from the output if present.
  4. Save to the app documents dir: photos/<uuid>.jpg. Also create a 240px thumbnail: thumbs/<uuid>.jpg.
  5. Delete the original temp camera file. Target size per photo: about 150 to 400 KB.
3.4 Saving an expense: on "Lưu khoản chi", validate, insert into local DB with syncStatus = pending, show toast "Đã lưu khoản chi", return to the list, and trigger the sync engine. Saving must work with zero internet and must never wait for the network.
3.5 Sync trigger points: app start, app resume, connectivity changes from offline to online, after saving/editing/deleting, pull-to-refresh, "Đồng bộ ngay", and a periodic background task (WorkManager, about every 6 hours, only when connected). Only one sync run at a time (use a mutex/flag).
3.6 Offline location handling: GPS works without internet, so at capture store lat/lng. The address text needs internet (reverse geocoding). If offline at capture, the watermark shows coordinates and the "Địa điểm" field is pre-filled with the coordinates. When online later, run reverse geocoding for records that have lat/lng but no address and update ONLY the address field of the record (the burned-in watermark on the photo does not change; this is expected and must be noted in REPORT.md).
3.7 First login on a new device / reinstall: after Google sign-in, if the local DB is empty, restore the user's records from Firestore (paginated, 100 per page, newest first), saving them locally with syncStatus = synced. Photos are shown from imageUrl via a network image with disk cache (thumbnail from the same URL), not re-downloaded in bulk.
3.8 Delete: soft delete locally (deleted = true, syncStatus = pending); the sync engine then deletes the Firestore document and removes the local files. Edit: update the local record, syncStatus = pending, updatedAt = now.
3.9 Month boundaries and time zone: store timestamps as UTC epoch milliseconds, display in local time (Asia/Ho_Chi_Minh by device). Month grouping uses local time.

##########################################################
PART 4. LOGIC DETAILS
##########################################################
4.1 Data model "Expense" (local SQLite table "expenses" and Firestore document):
  id (UUID v4 string, generated on device; it is also the Firestore doc id)
  title (string, required, max 100)
  amountVnd (integer, required, > 0, max 999.999.999; never use floating point for money)
  category (string, one of the fixed list; default "Khác")
  note (string, max 500, optional)
  takenAt (int, UTC ms)
  lat, lng (double, nullable)
  address (string, nullable)
  localImagePath, localThumbPath (string, local only, never sent to Firestore)
  imageUrl (string, nullable; from imgBB "data.url"), imageDeleteUrl (nullable; from "data.delete_url"), thumbUrl (nullable; from imgBB thumb url)
  syncStatus (pending | syncing | synced | failed)
  retryCount (int), lastError (string, nullable)
  deleted (bool), createdAt (UTC ms), updatedAt (UTC ms)
  Indexes: takenAt, syncStatus, category.
  Use a DB migration version number from day one.
4.2 Settings (shared_preferences): themeMode, monthlyBudgetVnd, photoQuality, wifiOnlySync, lastSyncAt.
4.3 Money formatting: show as 1.250.000 ₫ (dot as thousand separator). MoneyField accepts digits only, formats while typing, stores an integer.
4.4 Sync state machine for each expense:
  pending -> syncing -> synced (success)
  syncing -> failed (error; retryCount + 1; lastError saved)
  failed -> pending (when retried automatically by backoff or manually via "Thử lại")
  On app start, any record stuck in "syncing" must be reset to "pending" (the app may have been killed mid-sync).
4.5 Sync algorithm (process records ordered by updatedAt ascending, max 5 at a time sequentially, not in parallel, to save RAM and bandwidth):
  For a record with deleted = false:
   1. If imageUrl is null and the local image exists: upload to imgBB; on success save imageUrl, imageDeleteUrl, thumbUrl to the local DB IMMEDIATELY (so a crash after upload does not cause a re-upload).
   2. Write the document to Firestore at locketnote_users/{uid}/expenses/{id} with set(merge) using fields from 4.1 except local-only fields; use serverTimestamp for "syncedAt".
   3. Mark synced.
  For a record with deleted = true: delete the Firestore document (ignore "not found"), then delete the local record and files. (The imgBB image is left in place; store nothing else.)
  Idempotency: re-running any step must never create duplicates (the UUID is the doc id; do not upload to imgBB if imageUrl exists).
  Retry/backoff: automatic retry after 1, 5, 15, 60 minutes by retryCount; after 5 failures stay "failed" until the user taps "Thử lại". Respect the "Chỉ đồng bộ khi dùng Wi-Fi" setting.
  Errors: network timeout 30s for upload, 15s for Firestore. Distinguish "no connection" (leave as pending, no retryCount increase) from real errors (imgBB 4xx/5xx, permission denied).
4.6 Conflict rule: last-write-wins by updatedAt. Only the owner uses the data, so this is enough.
4.7 Validation: title not empty; amount > 0; takenAt <= now (không được ở tương lai, dung sai lệch đồng hồ tối đa 5 phút trên Firestore: takenAt <= request.time + 5m); note trimmed.
4.8 Summary calculations (local SQL queries, not loading everything into memory): total per month, total per day, total per category, top 3 expenses, comparison with the previous month (percent, handle previous = 0 by showing no percent). Budget progress = total / budget, capped visually at 100%, turns warning color at 80% and danger color at 100%.
4.9 CSV export: columns "Ngày giờ, Tên món, Số tiền, Danh mục, Địa điểm, Ghi chú, Link ảnh"; UTF-8 WITH BOM so Excel shows Vietnamese correctly; file saved to the temp dir and shared with share_plus.
4.10 Pagination: the list loads one month at a time, 50 rows per page (lazy loading with ListView.builder). Thumbnails use Image.file with cacheWidth set to 2x the displayed size. Never decode full-size photos in list screens.
4.11 Error handling: no screen may crash on missing permission, no GPS, no camera, no internet, full storage, or corrupted/missing image file (show a placeholder icon). Log errors with debugPrint only. No analytics, no crash-reporting packages.

##########################################################
PART 5. BACKEND AND TECH STACK
##########################################################
5.1 Folder structure (do not change):
  lib/main.dart, lib/app.dart
  lib/config/ (secrets.example.dart, secrets.dart [git-ignored], constants.dart)
  lib/theme/ (colors, text styles, glass theme extension)
  lib/models/ (expense.dart, app_settings.dart)
  lib/data/ (local_db.dart, expense_repository.dart, settings_store.dart)
  lib/services/ (auth_service.dart, camera_service.dart, location_service.dart, photo_pipeline.dart, imgbb_service.dart, firestore_service.dart, sync_engine.dart, connectivity_service.dart, export_service.dart, background_sync.dart)
  lib/screens/ (login, permissions, camera, add_expense, expense_list, expense_detail, summary, settings, sync_sheet)
  lib/widgets/ (all reusable widgets from 2.8)
  lib/utils/ (money_format.dart, date_format.dart, validators.dart)
  test/ (unit tests)
5.2 Packages (use only these; justify any extra in REPORT.md): firebase_core, firebase_auth, google_sign_in, cloud_firestore, camera, geolocator, geocoding, permission_handler, sqflite, path_provider, path, shared_preferences, connectivity_plus, workmanager, http (or dio, choose one), flutter_image_compress, uuid, intl, go_router, share_plus, csv. Roadmap packages (0.15): flutter_local_notifications, timezone, image_picker, google_mlkit_text_recognition, google_mlkit_barcode_scanning. State management: Riverpod (flutter_riverpod) only. No other state management, no heavy chart/animation/UI-kit packages.
5.3 Firestore:
  - Collection path: locketnote_users/{uid}/expenses/{expenseId}
  - Set Firestore's own cache size (cacheSizeBytes) to a small value (for example 10 MB) because SQLite is the main offline store.
  - Create the file firestore.rules in the project root: users can read/write only documents under their own uid, and validate that title is a string up to 100 chars and amountVnd is an integer greater than 0.
  - Create firestore.indexes.json only if a composite index is really needed.
5.4 imgBB: endpoint POST https://api.imgbb.com/1/upload with multipart fields "key" (from secrets.dart) and "image" (file or base64). Parse data.url, data.thumb.url, data.delete_url. Do not set expiration (photos are kept permanently). Show a clear error if the key is missing: "Chưa cấu hình khóa imgBB".
5.5 Secrets: lib/config/secrets.dart contains the imgBB key and is listed in .gitignore; provide secrets.example.dart. google-services.json and any key files are also git-ignored. Add a note in REPORT.md: the imgBB key inside an app can be extracted from the APK, so later it should move to a small server/Cloud Function; do NOT build that now.
5.6 Android: minSdk 23 or as required; permissions CAMERA, ACCESS_FINE_LOCATION, ACCESS_COARSE_LOCATION, INTERNET, ACCESS_NETWORK_STATE; configure WorkManager; set the app name to "Locket Note" and portrait orientation only. Do not request background location.
5.7 Tests: write unit tests for money formatting, validators, sync state transitions (with a fake imgBB/Firestore), month aggregation, and CSV output. All tests must pass.

##########################################################
PART 6. STEPS (run all in order, one commit each)
##########################################################
S0  Create SPEC.md and REPORT.md (0.1). Apply the DISK RULE 0.10 FIRST: create D:\dev\downloads and D:\dev\temp, set environment variables, download and extract Flutter SDK into D:\dev\flutter, JDK (17) into D:\dev\jdk, Android command-line tools + platform-tools + one platform + build-tools into D:\dev\android-sdk, run "flutter config --android-sdk D:\dev\android-sdk", accept licenses, run "flutter doctor -v" and record the full output and every path used in REPORT.md under "Environment setup". Verify nothing new was written to C: (check that C:\src does not exist and that the pub cache and gradle home are on D). Then git init, .gitignore (including secrets.dart, google-services.json, build outputs), create the Flutter project in the current folder with the folder structure 5.1, add packages 5.2. Commit.
S1  Theme system: colors, glass theme extension, text styles, bundled font, light/dark/system switching, gradient background widget. Then all reusable widgets (2.8) with a simple internal "widget gallery" screen reachable only in debug mode.
S2  Models, SQLite (local_db.dart, migrations), repository, settings store, money/date utils, validators + their unit tests.
S3  Auth: Google sign-in/out with Firebase Auth, login screen, auth gate in routing. If Firebase config files are missing, make the app compile and show a clear message; list the manual steps in REPORT.md.
S4  Permissions screen, location service, camera service, camera screen (preview, flash, switch camera, live watermark preview).
S5  Photo pipeline (resize, watermark with Canvas, JPEG compress, thumbnail, EXIF strip) running off the UI thread + the "Thêm khoản chi" screen + save to local DB.
S6  List screen (summary card, filters, search, grouping by day, pagination, empty state, offline banner) and the floating tab bar with all tabs wired.
S7  Detail screen: view, edit, delete (soft delete), full-screen photo.
S8  Services: connectivity, imgBB upload, Firestore service, sync engine (4.4 and 4.5), background sync, sync sheet, SyncBadge wiring, "Đồng bộ ngay", Wi-Fi-only option, restore on first login (3.7), reverse geocoding backfill (3.6). Add tests with fakes.
S9  Summary screen: queries, donut + bar charts with CustomPainter, comparison, top 3, CSV export.
S10 Settings screen: theme, budget, photo quality, sync info, sign-out.
S11 Hardening: re-check every error case in 4.11, low-RAM review (no full-size images in lists, dispose camera and controllers, no memory leaks), run all tests and flutter analyze until clean, write firestore.rules, update README.md (how to configure Firebase, imgBB key, how to run on a real phone, where everything is installed on D:).
S12 Final: in REPORT.md write the final checklist of every screen and feature from Parts 2 to 4 marked done/not done, the full list under "Manual steps for the user", and known limitations. Reply in the chat with at most 5 lines.

Begin now with Part 0.1 (create SPEC.md and REPORT.md), then S0 following the DISK RULE 0.10.

##########################################################
PART 8. ROADMAP
##########################################################
Phase B: Fixes + local notifications (B1 UI auto update, B2 faster GPS, B3 local notifications, B4 release v1.2.0+5).
Phase C: Groups / Shared Ledgers (docs/SPEC_GROUP.md).
Phase D: Meter scan / Quét tính số điện nước (docs/SPEC_METER.md).
Phase E: Parcel check / Quét QR hàng (docs/SPEC_PARCEL.md).
Order of execution: Phase B -> Phase C -> Phase D -> Phase E.

