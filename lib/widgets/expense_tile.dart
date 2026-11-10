import 'dart:io';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';
import '../theme/text_styles.dart';
import '../utils/money_format.dart';
import 'sync_badge.dart';

class ExpenseTile extends StatelessWidget {
  final String title;
  final int amountVnd;
  final String category;
  final String timeFormatted;
  final String? localThumbPath;
  final String? imageUrl;
  final SyncBadgeState syncState;
  final VoidCallback? onTap;

  const ExpenseTile({
    super.key,
    required this.title,
    required this.amountVnd,
    required this.category,
    required this.timeFormatted,
    this.localThumbPath,
    this.imageUrl,
    required this.syncState,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final glassTheme = Theme.of(context).extension<GlassTheme>() ?? GlassTheme.light;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget thumbnailWidget;
    if (localThumbPath != null && File(localThumbPath!).existsSync()) {
      thumbnailWidget = Image.file(
        File(localThumbPath!),
        width: 64,
        height: 64,
        fit: BoxFit.cover,
        cacheWidth: 128,
        errorBuilder: (context, error, stackTrace) => _buildPlaceholder(isDark),
      );
    } else if (imageUrl != null && imageUrl!.isNotEmpty) {
      thumbnailWidget = Image.network(
        imageUrl!,
        width: 64,
        height: 64,
        fit: BoxFit.cover,
        cacheWidth: 128,
        errorBuilder: (context, error, stackTrace) => _buildPlaceholder(isDark),
      );
    } else {
      thumbnailWidget = _buildPlaceholder(isDark);
    }

    // Performance rule 2.5: NO BackdropFilter here! Plain semi-transparent fill only.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: glassTheme.listRowFillColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: glassTheme.borderColorStart.withValues(alpha: isDark ? 0.15 : 0.25),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: thumbnailWidget,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$timeFormatted · $category',
                        style: AppTextStyles.caption.copyWith(
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      MoneyFormat.format(amountVnd),
                      style: AppTextStyles.body.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 6),
                    SyncBadge(
                      state: syncState,
                      compact: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholder(bool isDark) {
    return Container(
      width: 64,
      height: 64,
      color: isDark ? const Color(0x33FFFFFF) : const Color(0x1F0F172A),
      child: Icon(
        Icons.receipt_long_rounded,
        size: 28,
        color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
      ),
    );
  }
}
