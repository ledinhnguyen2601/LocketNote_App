import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';
import '../theme/text_styles.dart';

class MonthPicker extends StatelessWidget {
  final DateTime selectedMonth;
  final ValueChanged<DateTime> onMonthChanged;

  const MonthPicker({
    super.key,
    required this.selectedMonth,
    required this.onMonthChanged,
  });

  void _previousMonth() {
    onMonthChanged(DateTime(selectedMonth.year, selectedMonth.month - 1, 1));
  }

  void _nextMonth() {
    onMonthChanged(DateTime(selectedMonth.year, selectedMonth.month + 1, 1));
  }

  @override
  Widget build(BuildContext context) {
    final glassTheme = Theme.of(context).extension<GlassTheme>() ?? GlassTheme.light;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = 'Tháng ${selectedMonth.month}/${selectedMonth.year}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: glassTheme.fillColor.withValues(alpha: isDark ? 0.15 : 0.35),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          width: 1,
          color: glassTheme.borderColorStart.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded),
            iconSize: 22,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
            onPressed: _previousMonth,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              text,
              style: AppTextStyles.bodyMedium.copyWith(
                fontWeight: FontWeight.w600,
                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right_rounded),
            iconSize: 22,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
            onPressed: _nextMonth,
          ),
        ],
      ),
    );
  }
}
