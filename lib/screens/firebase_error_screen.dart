import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../widgets/buttons.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

class FirebaseInitErrorScreen extends StatelessWidget {
  final String error;
  final VoidCallback? onRetry;

  const FirebaseInitErrorScreen({
    super.key,
    required this.error,
    this.onRetry,
  });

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
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                            .withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                              .withValues(alpha: 0.4),
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        Icons.cloud_off_rounded,
                        color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                        size: 40,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Lỗi kết nối Firebase',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.title.copyWith(
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Ứng dụng không thể khởi tạo Firebase. Vui lòng kiểm tra lại cấu hình google-services.json hoặc kết nối mạng.',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.body.copyWith(
                        color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                            .withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                              .withValues(alpha: 0.2),
                        ),
                      ),
                      child: SelectableText(
                        error,
                        style: AppTextStyles.caption.copyWith(
                          color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    if (onRetry != null)
                      PrimaryButton(
                        label: 'Thử lại',
                        icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                        onPressed: onRetry!,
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

