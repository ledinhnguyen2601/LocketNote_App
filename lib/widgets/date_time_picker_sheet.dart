import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';
import '../theme/text_styles.dart';

class DateTimePickerSheet extends StatefulWidget {
  final DateTime initialDateTime;
  final DateTime? minimumDate;
  final DateTime? maximumDate;

  const DateTimePickerSheet({
    super.key,
    required this.initialDateTime,
    this.minimumDate,
    this.maximumDate,
  });

  static Future<DateTime?> show(
    BuildContext context, {
    required DateTime initialDateTime,
    DateTime? minimumDate,
    DateTime? maximumDate,
  }) {
    return showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.5),
      builder: (ctx) => DateTimePickerSheet(
        initialDateTime: initialDateTime,
        minimumDate: minimumDate,
        maximumDate: maximumDate,
      ),
    );
  }

  @override
  State<DateTimePickerSheet> createState() => _DateTimePickerSheetState();
}

class _DateTimePickerSheetState extends State<DateTimePickerSheet> {
  late DateTime _selectedDateTime;
  late final DateTime _maxDate;
  late final DateTime _minDate;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    DateTime max = widget.maximumDate ?? now;
    if (max.isAfter(now)) {
      max = now;
    }
    _maxDate = max;
    _minDate = widget.minimumDate ?? DateTime(2020);

    DateTime initial = widget.initialDateTime;
    if (initial.isAfter(_maxDate)) initial = _maxDate;
    if (initial.isBefore(_minDate)) initial = _minDate;
    _selectedDateTime = initial;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glassTheme = Theme.of(context).extension<GlassTheme>() ??
        (isDark ? GlassTheme.dark : GlassTheme.light);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: glassTheme.blurSigma,
          sigmaY: glassTheme.blurSigma,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xF20F172A) : const Color(0xF5FFFFFF),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border(
              top: BorderSide(
                width: 1.5,
                color: isDark ? const Color(0x33FFFFFF) : const Color(0x1F000000),
              ),
            ),
            boxShadow: glassTheme.shadows,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag handle
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header Bar (Hủy - Title - Xong)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        key: const Key('date_picker_cancel_button'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                        ),
                        onPressed: () => Navigator.of(context).pop(null),
                        child: Text(
                          'Hủy',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.lightTextSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        'Chọn ngày & giờ',
                        style: AppTextStyles.heading.copyWith(
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.lightTextPrimary,
                          fontSize: 16,
                        ),
                      ),
                      ElevatedButton(
                        key: const Key('date_picker_confirm_button'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              isDark ? AppColors.darkAccent : AppColors.lightAccent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          minimumSize: const Size(64, 42),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                        ),
                        onPressed: () =>
                            Navigator.of(context).pop(_selectedDateTime),
                        child: Text(
                          'Xong',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, thickness: 0.5),
                // Cupertino Date & Time Wheel Picker
                SizedBox(
                  height: 230,
                  child: CupertinoTheme(
                    data: CupertinoThemeData(
                      brightness: isDark ? Brightness.dark : Brightness.light,
                      textTheme: CupertinoTextThemeData(
                        dateTimePickerTextStyle: AppTextStyles.body.copyWith(
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.lightTextPrimary,
                          fontSize: 19,
                        ),
                      ),
                    ),
                    child: CupertinoDatePicker(
                      mode: CupertinoDatePickerMode.dateAndTime,
                      use24hFormat: true,
                      initialDateTime: _selectedDateTime,
                      minimumDate: _minDate,
                      maximumDate: _maxDate,
                      onDateTimeChanged: (DateTime newDateTime) {
                        _selectedDateTime = newDateTime;
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
