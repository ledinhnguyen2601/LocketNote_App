import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/expense_providers.dart';
import '../data/meter_providers.dart';
import '../models/meter.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/glass_card.dart';
import '../widgets/glass_text_field.dart';
import '../widgets/gradient_background.dart';

class CreateMeterScreen extends ConsumerStatefulWidget {
  final Meter? meter; // Non-null when editing

  const CreateMeterScreen({super.key, this.meter});

  @override
  ConsumerState<CreateMeterScreen> createState() => _CreateMeterScreenState();
}

class _CreateMeterScreenState extends ConsumerState<CreateMeterScreen> {
  late TextEditingController _nameController;
  late TextEditingController _unitPriceController;
  late TextEditingController _fixedFeeController;
  late TextEditingController _digitsController;

  String _kind = 'electric'; // 'electric' | 'water'
  bool _hasRedDecimalDigit = true;
  bool _enableReminder = false;
  int _reminderDay = 30;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 20, minute: 0);

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final m = widget.meter;
    if (m != null) {
      _nameController = TextEditingController(text: m.name);
      _unitPriceController = TextEditingController(text: m.unitPrice.toString());
      _fixedFeeController = TextEditingController(text: m.fixedFee.toString());
      _digitsController = TextEditingController(text: m.counterDigits.toString());
      _kind = m.kind;
      _hasRedDecimalDigit = m.hasRedDecimalDigit;
      _enableReminder = m.reminderDay != null;
      _reminderDay = m.reminderDay ?? 30;
      if (m.reminderTime != null && m.reminderTime!.contains(':')) {
        final parts = m.reminderTime!.split(':');
        _reminderTime = TimeOfDay(
          hour: int.tryParse(parts[0]) ?? 20,
          minute: int.tryParse(parts[1]) ?? 0,
        );
      }
    } else {
      _nameController = TextEditingController();
      _unitPriceController = TextEditingController(text: '3500');
      _fixedFeeController = TextEditingController(text: '0');
      _digitsController = TextEditingController(text: '5');
      _kind = 'electric';
      _hasRedDecimalDigit = true;
      _enableReminder = false;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _unitPriceController.dispose();
    _fixedFeeController.dispose();
    _digitsController.dispose();
    super.dispose();
  }

  void _onKindChanged(String newKind) {
    setState(() {
      _kind = newKind;
      if (widget.meter == null) {
        if (_kind == 'electric') {
          _unitPriceController.text = '3500';
          _hasRedDecimalDigit = true;
        } else {
          _unitPriceController.text = '12000';
          _hasRedDecimalDigit = false;
        }
      }
    });
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime,
    );
    if (picked != null) {
      setState(() {
        _reminderTime = picked;
      });
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      AppToast.showError(context, 'Vui lòng nhập tên công tơ');
      return;
    }

    final unitPrice = int.tryParse(_unitPriceController.text.replaceAll('.', '').replaceAll(',', '')) ?? -1;
    if (unitPrice < 0) {
      AppToast.showError(context, 'Đơn giá không hợp lệ');
      return;
    }

    final fixedFee = int.tryParse(_fixedFeeController.text.replaceAll('.', '').replaceAll(',', '')) ?? 0;
    final digits = int.tryParse(_digitsController.text) ?? 5;
    if (digits < 1 || digits > 10) {
      AppToast.showError(context, 'Số lượng chữ số phải từ 1 đến 10');
      return;
    }

    setState(() => _isSaving = true);

    try {
      final repo = ref.read(meterRepositoryProvider);
      final activeLedgerId = ref.read(activeLedgerIdProvider);
      final user = ref.read(authStateProvider).value;
      final uid = user?.uid ?? 'anonymous';
      final effectiveLedgerId = activeLedgerId.isNotEmpty
          ? activeLedgerId
          : 'personal_$uid';

      final hh = _reminderTime.hour.toString().padLeft(2, '0');
      final mm = _reminderTime.minute.toString().padLeft(2, '0');
      final reminderTimeStr = _enableReminder ? '$hh:$mm' : null;
      final reminderDayVal = _enableReminder ? _reminderDay : null;

      final isEditing = widget.meter != null;
      late final Meter savedMeter;

      if (isEditing) {
        savedMeter = widget.meter!.copyWith(
          name: name,
          kind: _kind,
          unitLabel: _kind == 'electric' ? 'kWh' : 'm³',
          unitPrice: unitPrice,
          fixedFee: fixedFee,
          counterDigits: digits,
          hasRedDecimalDigit: _hasRedDecimalDigit,
          reminderDay: reminderDayVal,
          reminderTime: reminderTimeStr,
          updatedAt: DateTime.now().toUtc(),
          syncStatus: 'pending',
        );
        await repo.updateMeter(savedMeter);
      } else {
        savedMeter = Meter.create(
          ledgerId: effectiveLedgerId,
          name: name,
          kind: _kind,
          unitLabel: _kind == 'electric' ? 'kWh' : 'm³',
          unitPrice: unitPrice,
          fixedFee: fixedFee,
          counterDigits: digits,
          hasRedDecimalDigit: _hasRedDecimalDigit,
          reminderDay: reminderDayVal,
          reminderTime: reminderTimeStr,
          createdBy: uid,
        );
        await repo.insertMeter(savedMeter);
      }

      // Schedule or cancel reminder via NotificationService (M8)
      if (_enableReminder && reminderDayVal != null) {
        await NotificationService.instance.scheduleMeterReminder(
          meterId: savedMeter.id,
          meterName: savedMeter.name,
          dayOfMonth: reminderDayVal,
          hour: _reminderTime.hour,
          minute: _reminderTime.minute,
        );
      } else {
        await NotificationService.instance.cancelMeterReminder(savedMeter.id);
      }

      if (mounted) {
        AppToast.showSuccess(
          context,
          isEditing ? 'Đã cập nhật công tơ' : 'Đã tạo công tơ thành công',
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, 'Lỗi lưu công tơ: $e');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEditing = widget.meter != null;

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
                      onPressed: () => context.pop(),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isEditing ? 'Sửa công tơ' : 'Tạo công tơ mới',
                      style: AppTextStyles.title.copyWith(
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                    ),
                  ],
                ),
              ),

              // Form
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  children: [
                    // Type selector
                    GlassCard(
                      borderRadius: 18,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Loại công tơ',
                            style: AppTextStyles.captionMedium.copyWith(
                              fontWeight: FontWeight.w600,
                              color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _KindChoiceTile(
                                  label: 'Điện (kWh)',
                                  icon: Icons.bolt_rounded,
                                  selected: _kind == 'electric',
                                  color: Colors.amber.shade700,
                                  onTap: () => _onKindChanged('electric'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _KindChoiceTile(
                                  label: 'Nước (m³)',
                                  icon: Icons.water_drop_rounded,
                                  selected: _kind == 'water',
                                  color: Colors.blue.shade600,
                                  onTap: () => _onKindChanged('water'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Basic info
                    GlassCard(
                      borderRadius: 18,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tên công tơ',
                            style: AppTextStyles.captionMedium.copyWith(
                              fontWeight: FontWeight.w600,
                              color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          GlassTextField(
                            controller: _nameController,
                            hintText: _kind == 'electric' ? 'Ví dụ: Điện phòng 3' : 'Ví dụ: Nước sinh hoạt',
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Đơn giá (₫ / ${_kind == 'electric' ? 'kWh' : 'm³'})',
                                      style: AppTextStyles.captionMedium.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    GlassTextField(
                                      controller: _unitPriceController,
                                      hintText: '3500',
                                      keyboardType: TextInputType.number,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Phí cố định (₫)',
                                      style: AppTextStyles.captionMedium.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    GlassTextField(
                                      controller: _fixedFeeController,
                                      hintText: '0',
                                      keyboardType: TextInputType.number,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Số chữ số trên mặt',
                                      style: AppTextStyles.captionMedium.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    GlassTextField(
                                      controller: _digitsController,
                                      hintText: '5',
                                      keyboardType: TextInputType.number,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'Số đỏ cuối là phần thập phân',
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.w500,
                                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                              ),
                            ),
                            subtitle: Text(
                              _kind == 'electric'
                                  ? 'Đa số công tơ điện cơ có 1 số đỏ cuối là hàng 0.1 kWh'
                                  : 'Đa số đồng hồ nước cơ chỉ đọc hàng số màu đen',
                              style: AppTextStyles.caption.copyWith(
                                color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                              ),
                            ),
                            value: _hasRedDecimalDigit,
                            onChanged: (val) => setState(() => _hasRedDecimalDigit = val),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Reminder section (M8)
                    GlassCard(
                      borderRadius: 18,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'Nhắc chốt số hàng tháng',
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.w600,
                                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                              ),
                            ),
                            subtitle: Text(
                              'Thông báo nhắc nhở quét chỉ số đúng ngày',
                              style: AppTextStyles.caption.copyWith(
                                color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                              ),
                            ),
                            value: _enableReminder,
                            onChanged: (val) => setState(() => _enableReminder = val),
                          ),
                          if (_enableReminder) ...[
                            const Divider(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Ngày trong tháng (1 - 31)', style: AppTextStyles.caption),
                                      const SizedBox(height: 4),
                                      DropdownButtonFormField<int>(
                                        initialValue: _reminderDay,
                                        decoration: InputDecoration(
                                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        ),
                                        items: List.generate(31, (i) => i + 1).map((d) {
                                          return DropdownMenuItem(value: d, child: Text('Ngày $d'));
                                        }).toList(),
                                        onChanged: (val) {
                                          if (val != null) setState(() => _reminderDay = val);
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Giờ nhắc', style: AppTextStyles.caption),
                                      const SizedBox(height: 4),
                                      InkWell(
                                        onTap: _pickReminderTime,
                                        borderRadius: BorderRadius.circular(12),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                                          decoration: BoxDecoration(
                                            border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.access_time_rounded, size: 18),
                                              const SizedBox(width: 8),
                                              Text(
                                                '${_reminderTime.hour.toString().padLeft(2, '0')}:${_reminderTime.minute.toString().padLeft(2, '0')}',
                                                style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.w600),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    PrimaryButton(
                      label: isEditing ? 'Lưu thay đổi' : 'Tạo công tơ',
                      isLoading: _isSaving,
                      onPressed: _save,
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KindChoiceTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _KindChoiceTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color : Colors.grey.withValues(alpha: 0.3),
            width: selected ? 2.0 : 1.0,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? color : Colors.grey, size: 28),
            const SizedBox(height: 6),
            Text(
              label,
              style: AppTextStyles.captionMedium.copyWith(
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                color: selected ? color : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
