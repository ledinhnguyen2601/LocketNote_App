import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../data/expense_providers.dart';
import '../services/camera_service.dart';
import '../services/location_service.dart';
import '../services/permission_service.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/date_format.dart';
import '../widgets/buttons.dart';
import '../widgets/ledger_picker_sheet.dart';

class CameraScreen extends ConsumerStatefulWidget {
  const CameraScreen({super.key});

  @override
  ConsumerState<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends ConsumerState<CameraScreen> with WidgetsBindingObserver {
  final CameraService _cameraService = CameraService();
  LocationData _locationData = const LocationData();
  bool _isLoading = true;
  bool _cameraPermissionDenied = false;
  bool _isTakingPicture = false;
  String _currentTimeString = '';
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _updateClock();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) => _updateClock());

    if (kIsWeb) {
      _isLoading = false;
      return;
    }

    // Task B2 a: Start location request immediately when camera screen opens
    LocationService.startLocationFix(onUpdate: (loc) {
      if (mounted) {
        setState(() => _locationData = loc);
      }
    });

    _initializeCameraAndLocation();
  }

  void _updateClock() {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final formatted = AppDateFormat.formatDateTime(nowMs);
    if (mounted && _currentTimeString != formatted) {
      setState(() => _currentTimeString = formatted);
    }
  }

  Future<void> _initializeCameraAndLocation() async {
    setState(() {
      _isLoading = true;
      _cameraPermissionDenied = false;
    });

    // 1. Check existing permission status
    final permissions = await PermissionService.instance.checkPermissions();
    if (!permissions.cameraGranted) {
      if (permissions.cameraStatus.isPermanentlyDenied) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _cameraPermissionDenied = true;
          });
        }
        return;
      }

      // T5 a, c: Request sequentially in ONE place; CAMERA first, then LOCATION (10s timeout)
      final result = await PermissionService.instance.requestPermissionsSequentially(
        onCameraResult: (cameraGranted) {
          if (cameraGranted && mounted) {
            _initCameraPreview();
          }
        },
      );

      if (!result.cameraGranted) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _cameraPermissionDenied = true;
          });
        }
        return;
      }
    }

    // Camera granted: initialize preview immediately without waiting for location (T5 c)
    await _initCameraPreview();

    // 2. Fetch location in background with 10s timeout without blocking preview
    LocationService.getCurrentLocation().then((loc) {
      if (mounted) {
        setState(() => _locationData = loc);
      }
    });
  }

  Future<void> _initCameraPreview() async {
    if (_cameraService.isInitialized) return;
    final success = await _cameraService.initialize();
    if (mounted) {
      setState(() {
        _isLoading = false;
        _cameraPermissionDenied = !success && !_cameraService.isInitialized;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _cameraService.dispose();
    } else if (state == AppLifecycleState.resumed) {
      // T5 e: Returning from system settings re-checks permissions without infinite spinner
      _initializeCameraAndLocation();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clockTimer?.cancel();
    _cameraService.dispose();
    super.dispose();
  }

  Future<void> _onShutterTap() async {
    if (_isTakingPicture || !_cameraService.isInitialized) return;

    setState(() => _isTakingPicture = true);
    final takenAt = DateTime.now().toUtc().millisecondsSinceEpoch;

    // Task B2 d: At shutter wait at most 2 seconds for an address; otherwise burn coordinates and backfill later
    if (_locationData.lat != null && (_locationData.address == null || _locationData.address!.isEmpty)) {
      final addrSw = Stopwatch()..start();
      try {
        final addr = await LocationService.reverseGeocode(_locationData.lat!, _locationData.lng!)
            .timeout(const Duration(seconds: 2));
        if (addr != null && addr.isNotEmpty) {
          _locationData = LocationData(
            lat: _locationData.lat,
            lng: _locationData.lng,
            address: addr,
          );
          debugPrint('[LOC] Resolved address before shutter in ${addrSw.elapsedMilliseconds}ms');
        }
      } catch (_) {
        debugPrint('[LOC] Shutter address wait timed out (${addrSw.elapsedMilliseconds}ms); proceeding with coordinates');
      }
    }

    try {
      final xFile = await _cameraService.takePicture();
      if (xFile != null && mounted) {
        // Navigate to /add-expense with captured raw photo and location metadata
        context.push('/add-expense', extra: {
          'rawImagePath': xFile.path,
          'takenAt': takenAt,
          'lat': _locationData.lat,
          'lng': _locationData.lng,
          'address': _locationData.address,
        });
      }
    } catch (e) {
      debugPrint('Capture error: $e');
    } finally {
      if (mounted) {
        setState(() => _isTakingPicture = false);
      }
    }
  }

  Future<void> _pickWebImage(ImageSource source) async {
    if (_isTakingPicture) return;
    setState(() => _isTakingPicture = true);
    final takenAt = DateTime.now().toUtc().millisecondsSinceEpoch;
    try {
      final picker = ImagePicker();
      final xFile = await picker.pickImage(source: source, imageQuality: 85);
      if (xFile != null && mounted) {
        context.push('/add-expense', extra: {
          'rawImagePath': xFile.path,
          'takenAt': takenAt,
          'lat': _locationData.lat,
          'lng': _locationData.lng,
          'address': _locationData.address,
        });
      }
    } catch (e) {
      debugPrint('Web image pick error: $e');
    } finally {
      if (mounted) {
        setState(() => _isTakingPicture = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final activeLedger = ref.watch(activeLedgerProvider).value;
      final ledgerLabel = (activeLedger?.name.isNotEmpty ?? false)
          ? activeLedger!.name
          : ((activeLedger?.isShared ?? false) ? 'Sổ nhóm' : 'Sổ cá nhân');

      return Scaffold(
        backgroundColor: isDark ? AppColors.darkBgBase : AppColors.lightBgBase,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => context.pop(),
          ),
          title: Text(
            'Chụp / Chọn ảnh chi tiêu',
            style: AppTextStyles.heading.copyWith(
              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
            ),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.add_a_photo_rounded,
                    size: 64,
                    color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Ghi vào: $ledgerLabel',
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Chọn ảnh hóa đơn hoặc chụp trực tiếp từ trình duyệt.',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body.copyWith(
                      color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  PrimaryButton(
                    label: 'Chọn ảnh từ thiết bị',
                    icon: const Icon(Icons.photo_library_outlined, color: Colors.white, size: 18),
                    isLoading: _isTakingPicture,
                    onPressed: () => _pickWebImage(ImageSource.gallery),
                  ),
                  const SizedBox(height: 12),
                  SecondaryButton(
                    label: 'Chụp từ camera trình duyệt',
                    onPressed: () => _pickWebImage(ImageSource.camera),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (_cameraPermissionDenied) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.no_photography_outlined, color: Colors.white, size: 64),
                const SizedBox(height: 16),
                Text(
                  'Cần quyền Máy ảnh',
                  style: AppTextStyles.title.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  'Locket Note cần quyền truy cập máy ảnh để chụp hình món đồ bạn vừa mua. Vui lòng mở Cài đặt để cấp quyền.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body.copyWith(color: Colors.white70),
                ),
                const SizedBox(height: 24),
                PrimaryButton(
                  label: 'Mở Cài đặt',
                  icon: const Icon(Icons.settings_outlined, color: Colors.white, size: 18),
                  onPressed: () => openAppSettings(),
                ),
                const SizedBox(height: 12),
                SecondaryButton(
                  label: 'Quay lại',
                  onPressed: () => context.pop(),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_isLoading || !_cameraService.isInitialized) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Colors.white),
              const SizedBox(height: 16),
              Text(
                'Đang chuẩn bị máy ảnh...',
                style: AppTextStyles.body.copyWith(color: Colors.white70),
              ),
              const SizedBox(height: 24),
              SecondaryButton(
                label: 'Quay lại',
                width: 140,
                onPressed: () => context.pop(),
              ),
            ],
          ),
        ),
      );
    }

    final controller = _cameraService.controller!;
    final activeLedger = ref.watch(activeLedgerProvider).value;
    final ledgerName = activeLedger?.name ?? 'Sổ cá nhân';

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Full-screen camera preview
          Center(
            child: CameraPreview(controller),
          ),

          // Top Bar (close, flash toggle, switch camera, sync/online indicator)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.black.withValues(alpha: 0.6),
                      Colors.transparent,
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Close button
                    IconButton(
                      key: const Key('camera_close_button'),
                      icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                      padding: const EdgeInsets.all(12),
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      onPressed: () => context.pop(),
                    ),
                    // Task B2 c: Small GPS status pin: grey while searching, green when ready
                    Container(
                      key: const Key('camera_gps_pin'),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _locationData.isReady
                              ? const Color(0xFF4ADE80).withValues(alpha: 0.5)
                              : Colors.white24,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.location_on_rounded,
                            size: 15,
                            color: _locationData.isReady ? const Color(0xFF4ADE80) : Colors.white38,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _locationData.isReady ? 'GPS Sẵn sàng' : 'Tìm GPS...',
                            style: TextStyle(
                              color: _locationData.isReady ? const Color(0xFF4ADE80) : Colors.white60,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        // Flash mode toggle
                        IconButton(
                          key: const Key('camera_flash_button'),
                          icon: Icon(
                            _cameraService.flashMode == FlashMode.auto
                                ? Icons.flash_auto_rounded
                                : _cameraService.flashMode == FlashMode.always
                                    ? Icons.flash_on_rounded
                                    : Icons.flash_off_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                          padding: const EdgeInsets.all(12),
                          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                          onPressed: () async {
                            await _cameraService.toggleFlash();
                            setState(() {});
                          },
                        ),
                        // Switch camera button
                        if (_cameraService.hasMultipleCameras)
                          IconButton(
                            key: const Key('camera_switch_button'),
                            icon: const Icon(Icons.flip_camera_ios_rounded, color: Colors.white, size: 24),
                            padding: const EdgeInsets.all(12),
                            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                            onPressed: () async {
                              await _cameraService.switchCamera();
                              setState(() {});
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: GestureDetector(
                        key: const Key('camera_target_ledger_selector'),
                        onTap: () {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (_) => const LedgerPickerSheet(),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.book_outlined, size: 14, color: Colors.white70),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Ghi vào: $ledgerName',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.caption.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.expand_more_rounded, size: 16, color: Colors.white70),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Live Watermark Preview at bottom-left (Line 1: dd/MM/yyyy · HH:mm, Line 2: pin icon + address or coordinates)
          Positioned(
            left: 20,
            bottom: 120,
            right: 100,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _currentTimeString,
                    style: AppTextStyles.caption.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      shadows: const [Shadow(color: Colors.black87, blurRadius: 4)],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        size: 14,
                        color: _locationData.isReady ? const Color(0xFF4ADE80) : Colors.white38,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          _locationData.watermarkLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 12,
                            color: Colors.white70,
                            shadows: const [Shadow(color: Colors.black87, blurRadius: 4)],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Bottom Bar: Large Shutter Button (76px) + Thumbnail Placeholder
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.7),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    // Last photo thumbnail preview / placeholder
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white30),
                      ),
                      child: const Icon(Icons.photo_library_outlined, color: Colors.white, size: 22),
                    ),

                    // 76px Circular Shutter Button (Part 2.12 c)
                    GestureDetector(
                      onTap: _onShutterTap,
                      child: Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                        ),
                        padding: const EdgeInsets.all(4),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: _isTakingPicture ? null : AppColors.accentGradient,
                            color: _isTakingPicture ? Colors.white70 : null,
                          ),
                          child: _isTakingPicture
                              ? const Center(
                                  child: SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 3,
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                    ),
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),

                    // Spacer to balance gallery button
                    const SizedBox(width: 48, height: 48),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

