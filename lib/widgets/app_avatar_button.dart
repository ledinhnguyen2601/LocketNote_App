import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';
import '../theme/text_styles.dart';

/// Top-right circular avatar button (G12.2).
/// Touch target is at least 44x44.
/// Displays Google user photo or initial letter, opening "/settings" on tap.
class AppAvatarButton extends ConsumerWidget {
  const AppAvatarButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glassTheme = Theme.of(context).extension<GlassTheme>() ?? GlassTheme.light;

    final initial = (user?.displayName != null && user!.displayName!.trim().isNotEmpty)
        ? user.displayName!.trim()[0].toUpperCase()
        : ((user?.email != null && user!.email!.isNotEmpty)
            ? user.email![0].toUpperCase()
            : 'U');

    return Semantics(
      button: true,
      label: 'Cá nhân & Cài đặt',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => context.push('/settings'),
            child: Center(
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: glassTheme.fillColor.withValues(alpha: isDark ? 0.45 : 0.7),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.25)
                        : Colors.white.withValues(alpha: 0.8),
                    width: 1.5,
                  ),
                  boxShadow: glassTheme.shadows,
                ),
                child: ClipOval(
                  child: user?.photoUrl != null && user!.photoUrl!.isNotEmpty
                      ? Image.network(
                          user.photoUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => _buildInitial(initial, isDark),
                        )
                      : _buildInitial(initial, isDark),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInitial(String initial, bool isDark) {
    return Container(
      color: (isDark ? AppColors.darkAccent : AppColors.lightAccent).withValues(alpha: 0.2),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: AppTextStyles.heading.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
        ),
      ),
    );
  }
}

