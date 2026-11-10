import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';

enum SyncBadgeState {
  synced,
  pending,
  syncing,
  failed;

  static SyncBadgeState fromString(String status) {
    switch (status.toLowerCase()) {
      case 'synced':
        return SyncBadgeState.synced;
      case 'syncing':
        return SyncBadgeState.syncing;
      case 'failed':
        return SyncBadgeState.failed;
      case 'pending':
      default:
        return SyncBadgeState.pending;
    }
  }
}

class SyncBadge extends StatelessWidget {
  final SyncBadgeState state;
  final bool compact;

  const SyncBadge({
    super.key,
    required this.state,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Color color;
    IconData icon;
    String text;
    bool isSpinning = false;

    switch (state) {
      case SyncBadgeState.synced:
        color = isDark ? AppColors.darkSuccess : AppColors.lightSuccess;
        icon = Icons.cloud_done_rounded;
        text = 'Đã đồng bộ';
        break;
      case SyncBadgeState.pending:
        color = isDark ? AppColors.darkWarning : AppColors.lightWarning;
        icon = Icons.access_time_rounded;
        text = 'Chờ đồng bộ';
        break;
      case SyncBadgeState.syncing:
        color = isDark ? AppColors.darkAccent : AppColors.lightAccent;
        icon = Icons.sync_rounded;
        text = 'Đang đồng bộ';
        isSpinning = true;
        break;
      case SyncBadgeState.failed:
        color = isDark ? AppColors.darkDanger : AppColors.lightDanger;
        icon = Icons.error_outline_rounded;
        text = 'Lỗi đồng bộ';
        break;
    }

    if (compact) {
      return Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          shape: BoxShape.circle,
        ),
        child: isSpinning
            ? SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              )
            : Icon(icon, size: 14, color: color),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: color.withValues(alpha: 0.3),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isSpinning)
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            )
          else
            Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            text,
            style: AppTextStyles.overline.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}
