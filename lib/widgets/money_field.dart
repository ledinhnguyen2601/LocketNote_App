import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';
import '../theme/text_styles.dart';
import '../utils/money_format.dart';

class MoneyField extends StatefulWidget {
  final int initialAmount;
  final ValueChanged<int> onAmountChanged;
  final String? errorText;
  final bool autofocus;

  const MoneyField({
    super.key,
    this.initialAmount = 0,
    required this.onAmountChanged,
    this.errorText,
    this.autofocus = false,
  });

  @override
  State<MoneyField> createState() => _MoneyFieldState();
}

class _MoneyFieldState extends State<MoneyField> {
  late TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    final initialText = widget.initialAmount > 0
        ? MoneyFormat.formatWithoutSymbol(widget.initialAmount)
        : '';
    _controller = TextEditingController(text: initialText);
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(MoneyField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialAmount != widget.initialAmount) {
      final currentParsed = MoneyFormat.parseDigits(_controller.text);
      if (currentParsed != widget.initialAmount) {
        final newText = widget.initialAmount > 0
            ? MoneyFormat.formatWithoutSymbol(widget.initialAmount)
            : '';
        _controller.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: newText.length),
        );
      }
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    setState(() {
      _isFocused = _focusNode.hasFocus;
    });
  }

  void _onChanged(String value) {
    final parsed = MoneyFormat.parseDigits(value);
    final clamped = parsed > 999999999 ? 999999999 : parsed;
    final formatted = clamped > 0 ? MoneyFormat.formatWithoutSymbol(clamped) : '';

    if (_controller.text != formatted) {
      _controller.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    widget.onAmountChanged(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final glassTheme = Theme.of(context).extension<GlassTheme>() ?? GlassTheme.light;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;

    final borderColor = hasError
        ? (isDark ? AppColors.darkDanger : AppColors.lightDanger)
        : _isFocused
            ? (isDark ? AppColors.darkAccent : AppColors.lightAccent)
            : glassTheme.borderColorStart.withValues(alpha: 0.35);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: glassTheme.fillColor.withValues(alpha: isDark ? 0.14 : 0.32),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: borderColor,
              width: _isFocused || hasError ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  autofocus: widget.autofocus,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  onChanged: _onChanged,
                  style: AppTextStyles.moneyLarge.copyWith(
                    color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: '0',
                    hintStyle: AppTextStyles.moneyLarge.copyWith(
                      color: isDark
                          ? AppColors.darkTextTertiary.withValues(alpha: 0.5)
                          : AppColors.lightTextTertiary.withValues(alpha: 0.5),
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '₫',
                style: AppTextStyles.title.copyWith(
                  color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(
              widget.errorText!,
              style: AppTextStyles.caption.copyWith(
                color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
