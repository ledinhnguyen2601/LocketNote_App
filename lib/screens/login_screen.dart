import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _isLoading = false;

  Future<void> _handleGoogleSignIn() async {
    setState(() => _isLoading = true);
    try {
      final authService = ref.read(authServiceProvider);
      final user = await authService.signInWithGoogle();
      if (user != null && mounted) {
        AppToast.showSuccess(context, 'Đăng nhập thành công!');
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, 'Đăng nhập thất bại: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final authService = ref.watch(authServiceProvider);
    final isFirebaseConfigured = authService.isFirebaseAvailable;

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: GlassCard(
                borderRadius: 28,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // App Logo Icon
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        gradient: AppColors.accentGradient,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.gradientEnd.withValues(alpha: 0.35),
                            offset: const Offset(0, 8),
                            blurRadius: 20,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.photo_camera_rounded,
                        color: Colors.white,
                        size: 38,
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Title
                    Text(
                      'Chào mừng bạn đến với\nLocket Note',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.title.copyWith(
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Subtitle
                    Text(
                      'Chụp món đồ, ghi giá, cuối tháng tổng kết dễ dàng.',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.body.copyWith(
                        color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 36),

                    // Firebase status notice (if config pending)
                    if (!isFirebaseConfigured) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                          color: (isDark ? AppColors.darkWarning : AppColors.lightWarning)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (isDark ? AppColors.darkWarning : AppColors.lightWarning)
                                .withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: isDark ? AppColors.darkWarning : AppColors.lightWarning,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Chế độ thử nghiệm (Chờ cấu hình Firebase)',
                                style: AppTextStyles.caption.copyWith(
                                  color: isDark ? AppColors.darkWarning : AppColors.lightWarning,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // "Tiếp tục với Google" Button
                    PrimaryButton(
                      label: 'Tiếp tục với Google',
                      isLoading: _isLoading,
                      icon: const Icon(Icons.g_mobiledata_rounded, color: Colors.white, size: 28),
                      onPressed: _handleGoogleSignIn,
                    ),
                    const SizedBox(height: 20),

                    // Security & Privacy Note
                    Text(
                      'Dữ liệu của bạn được lưu an toàn và đồng bộ tự động.',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.caption.copyWith(
                        color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                      ),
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
}

