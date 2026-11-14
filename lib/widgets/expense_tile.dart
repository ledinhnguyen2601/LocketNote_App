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
  final String? creatorName;
  final bool hasDeleteRequest;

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
    this.creatorName,
    this.hasDeleteRequest = false,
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

    // Creator initial avatar (G8)
    Widget? creatorAvatar;
    if (creatorName != null && creatorName!.trim().isNotEmpty) {
      final initial = creatorName!.trim()[0].toUpperCase();
      creatorAvatar = Container(
        width: 18,
        height: 18,
        alignment: Alignment.center,
        margin: const EdgeInsets.only(right: 6),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
          shape: BoxShape.circle,
        ),
        child: Text(
          initial,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    }

    final tileContent = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glassTheme.listRowFillColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hasDeleteRequest
              ? (isDark ? AppColors.darkDanger : AppColors.lightDanger)
              : glassTheme.borderColorStart.withValues(alpha: isDark ? 0.15 : 0.25),
          width: hasDeleteRequest ? 1.5 : 1,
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
                if (hasDeleteRequest)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                            .withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        'Chờ trưởng duyệt',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                        ),
                      ),
                    ),
                  ),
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
                Row(
                  children: [
                    ?creatorAvatar,
                    Expanded(
                      child: Text(
                        '$timeFormatted · $category',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                      ),
                    ),
                  ],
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
    );

    // Performance rule 2.5: NO BackdropFilter here! Plain semi-transparent fill only.
    // G3: Visual dimming opacity 0.5 when deleteRequest is pending
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: hasDeleteRequest
              ? Opacity(opacity: 0.5, child: tileContent)
              : tileContent,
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
