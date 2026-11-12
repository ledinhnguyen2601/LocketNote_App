import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';
import '../theme/text_styles.dart';

enum ToastType {
  success,
  info,
  warning,
  error,
}

class AppToast {
  static void show(
    BuildContext context, {
    required String message,
    ToastType type = ToastType.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    messenger.showSnackBar(
      SnackBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        duration: duration,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        padding: EdgeInsets.zero,
        content: _ToastWidget(message: message, type: type),
      ),
    );
  }

  static void showSuccess(BuildContext context, String message) {
    show(context, message: message, type: ToastType.success);
  }

  static void showError(BuildContext context, String message) {
    show(context, message: message, type: ToastType.error);
  }

  static void showWarning(BuildContext context, String message) {
    show(context, message: message, type: ToastType.warning);
  }

  static void showInfo(BuildContext context, String message) {
    show(context, message: message, type: ToastType.info);
  }
}

class _ToastWidget extends StatelessWidget {
  final String message;
  final ToastType type;

  const _ToastWidget({
    required this.message,
    required this.type,
  });

  @override
  Widget build(BuildContext context) {
    final glassTheme = Theme.of(context).extension<GlassTheme>() ?? GlassTheme.light;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Color iconColor;
    IconData icon;

    switch (type) {
      case ToastType.success:
        iconColor = isDark ? AppColors.darkSuccess : AppColors.lightSuccess;
        icon = Icons.check_circle_rounded;
        break;
      case ToastType.warning:
        iconColor = isDark ? AppColors.darkWarning : AppColors.lightWarning;
        icon = Icons.warning_amber_rounded;
        break;
      case ToastType.error:
        iconColor = isDark ? AppColors.darkDanger : AppColors.lightDanger;
        icon = Icons.error_rounded;
        break;
      case ToastType.info:
        iconColor = isDark ? AppColors.darkAccent : AppColors.lightAccent;
        icon = Icons.info_rounded;
        break;
    }

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: glassTheme.blurSigma,
            sigmaY: glassTheme.blurSigma,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: glassTheme.fillColor.withValues(alpha: isDark ? 0.45 : 0.85),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: glassTheme.borderColorStart.withValues(alpha: 0.5),
                width: 1,
              ),
              boxShadow: glassTheme.shadows,
            ),
            child: Row(
              children: [
                Icon(icon, color: iconColor, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
