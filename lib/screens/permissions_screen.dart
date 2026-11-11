import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/permission_service.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../widgets/buttons.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key});

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> with WidgetsBindingObserver {
  bool _isPermanentlyDenied = false;
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermissionStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // T5 e: Returning from system settings must re-check permission status and update UI without infinite spinner
      _checkPermissionStatus();
    }
  }

  Future<void> _checkPermissionStatus() async {
    final result = await PermissionService.instance.checkPermissions();
    if (!mounted) return;

    setState(() {
      _isChecking = false;
      _isPermanentlyDenied = result.hasPermanentlyDenied;
    });

    if (result.cameraGranted && result.locationGranted) {
      if (mounted) {
        context.go('/');
      }
    }
  }

  Future<void> _requestPermissions() async {
    if (_isChecking) return;
    setState(() => _isChecking = true);

    try {
      final result = await PermissionService.instance.requestPermissionsSequentially();
      if (!mounted) return;

      if (result.hasPermanentlyDenied) {
        setState(() {
          _isPermanentlyDenied = true;
          _isChecking = false;
        });

        // T5 d: Show dialog pointing to system settings
        final confirmed = await ConfirmDialog.show(
          context,
          title: 'Cần cấp quyền trong Cài đặt',
          message:
              'Quyền Máy ảnh hoặc Vị trí đã bị từ chối vĩnh viễn. Vui lòng mở Cài đặt ứng dụng để cho phép truy cập.',
          confirmText: 'Mở cài đặt',
          cancelText: 'Để sau',
        );
        if (confirmed == true) {
          await openAppSettings();
        }
        return;
      }

      if (result.cameraGranted) {
        if (mounted) {
          context.go('/');
        }
      }
    } catch (e) {
      debugPrint('Permission request error: $e');
    } finally {
      if (mounted) {
        setState(() => _isChecking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: GlassCard(
                borderRadius: 28,
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Icon
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        gradient: AppColors.accentGradient,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.gradientEnd.withValues(alpha: 0.35),
                            offset: const Offset(0, 6),
                            blurRadius: 18,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.shield_outlined,
                        color: Colors.white,
                        size: 34,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Title
                    Text(
                      'Cấp quyền cho Locket Note',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.title.copyWith(
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Explanation
                    Text(
                      'Để ghi lại nhật ký chi tiêu sinh động và tự động đính kèm địa điểm, vui lòng cấp các quyền sau:',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.body.copyWith(
                        color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Camera permission item
                    _buildPermissionItem(
                      icon: Icons.camera_alt_outlined,
                      title: 'Máy ảnh',
                      subtitle: 'Chụp hình món đồ vừa mua để lưu vào nhật ký',
                      isDark: isDark,
                    ),
                    const SizedBox(height: 16),

                    // Location permission item
                    _buildPermissionItem(
                      icon: Icons.location_on_outlined,
                      title: 'Vị trí',
                      subtitle: 'Đóng dấu tọa độ và địa chỉ vào ảnh chi tiêu',
                      isDark: isDark,
                    ),
                    const SizedBox(height: 32),

                    // Action buttons
                    if (_isPermanentlyDenied) ...[
                      PrimaryButton(
                        label: 'Mở cài đặt',
                        icon: const Icon(Icons.settings_outlined, color: Colors.white, size: 20),
                        onPressed: () => openAppSettings(),
                      ),
                      const SizedBox(height: 12),
                    ] else ...[
                      PrimaryButton(
                        label: 'Cho phép',
                        isLoading: _isChecking,
                        onPressed: _requestPermissions,
                      ),
                      const SizedBox(height: 12),
                    ],

                    GhostButton(
                      label: 'Để sau',
                      onPressed: () => context.go('/'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isDark,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: (isDark ? AppColors.darkAccent : AppColors.lightAccent).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            icon,
            size: 24,
            color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTextStyles.bodyMedium.copyWith(
                  fontWeight: FontWeight.w600,
                  color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTextStyles.caption.copyWith(
                  color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

