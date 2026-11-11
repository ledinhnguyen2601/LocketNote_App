import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/secrets.dart';
import '../data/expense_repository.dart';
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
  String? _errorMessage;

  Future<void> _handleGoogleSignIn() async {
    // Task 3: If googleServerClientId is empty, show clear message instead of crashing
    if (!AppSecrets.hasGoogleServerClientId) {
      const msg = 'Chưa cấu hình Google Server Client ID trong secrets.dart';
      setState(() => _errorMessage = msg);
      AppToast.showError(context, msg);
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authService = ref.read(authServiceProvider);
      final user = await authService.signInWithGoogle();
      if (user != null) {
        await ref.read(expenseRepositoryProvider).claimUnassignedExpenses(user.uid);
        if (mounted) {
          AppToast.showSuccess(context, 'Đăng nhập thành công!');
        }
      }
    } catch (e) {
      if (mounted) {
        // Task 5: Short, readable Vietnamese error message on screen
        final readableError = AuthService.formatLoginError(e);
        setState(() => _errorMessage = readableError);
        AppToast.showError(context, readableError);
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
                    const SizedBox(height: 28),

                    // Unconfigured warning banner (Task 3)
                    if (!AppSecrets.hasGoogleServerClientId) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Chưa cấu hình Google Server Client ID trong secrets.dart.',
                                style: AppTextStyles.caption.copyWith(
                                  color: isDark ? Colors.amber[200] : Colors.amber[900],
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // On-screen readable login error (Task 5)
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: AppTextStyles.caption.copyWith(
                                  color: Colors.redAccent,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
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

