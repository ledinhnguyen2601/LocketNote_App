import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../widgets/buttons.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key});

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  bool _isPermanentlyDenied = false;
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    _checkPermissionStatus();
  }

  Future<void> _checkPermissionStatus() async {
    final cameraStatus = await Permission.camera.status;
    final locationStatus = await Permission.location.status;

    if (cameraStatus.isPermanentlyDenied || locationStatus.isPermanentlyDenied) {
      if (mounted) {
        setState(() => _isPermanentlyDenied = true);
      }
    }
  }

  Future<void> _requestPermissions() async {
    setState(() => _isChecking = true);
    try {
      final statuses = await [
        Permission.camera,
        Permission.location,
      ].request();

      final cameraDeniedForever = statuses[Permission.camera]?.isPermanentlyDenied ?? false;
      final locationDeniedForever = statuses[Permission.location]?.isPermanentlyDenied ?? false;

      if (cameraDeniedForever || locationDeniedForever) {
        if (mounted) {
          setState(() {
            _isPermanentlyDenied = true;
            _isChecking = false;
          });
        }
        return;
      }

      if (mounted) {
        context.go('/');
      }
    } catch (_) {
      if (mounted) {
        context.go('/');
      }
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

