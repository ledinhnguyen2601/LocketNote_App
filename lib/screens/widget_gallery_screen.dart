import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/constants.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../theme/theme_provider.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/category_chip.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/expense_tile.dart';
import '../widgets/floating_glass_tab_bar.dart';
import '../widgets/glass_card.dart';
import '../widgets/glass_text_field.dart';
import '../widgets/gradient_background.dart';
import '../widgets/money_field.dart';
import '../widgets/month_picker.dart';
import '../widgets/offline_banner.dart';
import '../widgets/section_header.dart';
import '../widgets/sync_badge.dart';

class WidgetGalleryScreen extends ConsumerStatefulWidget {
  const WidgetGalleryScreen({super.key});

  @override
  ConsumerState<WidgetGalleryScreen> createState() => _WidgetGalleryScreenState();
}

class _WidgetGalleryScreenState extends ConsumerState<WidgetGalleryScreen> {
  int _moneyAmount = 1250000;
  String _selectedCategory = AppConstants.defaultCategory;
  DateTime _selectedMonth = DateTime.now();
  int _currentTabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      extendBody: true,
      body: GradientBackground(
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
            children: [
              // Header & Theme Mode Switcher
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Widget Gallery',
                    style: AppTextStyles.title.copyWith(
                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                    ),
                  ),
                  PopupMenuButton<ThemeMode>(
                    initialValue: themeMode,
                    icon: Icon(
                      isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                      color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                    ),
                    onSelected: (mode) => ref.read(themeModeProvider.notifier).setThemeMode(mode),
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: ThemeMode.light, child: Text('Sáng')),
                      PopupMenuItem(value: ThemeMode.dark, child: Text('Tối')),
                      PopupMenuItem(value: ThemeMode.system, child: Text('Theo hệ thống')),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Offline Banner
              const OfflineBanner(),
              const SizedBox(height: 16),

              // GlassCard & Typography Demo
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Typography Display 32', style: AppTextStyles.display),
                    const SizedBox(height: 8),
                    Text('Title 24 SemiBold', style: AppTextStyles.title),
                    const SizedBox(height: 8),
                    Text('Heading 18 SemiBold', style: AppTextStyles.heading),
                    const SizedBox(height: 8),
                    Text('Body 16 Regular', style: AppTextStyles.body),
                    const SizedBox(height: 8),
                    Text('Caption 13 Regular', style: AppTextStyles.caption),
                    const SizedBox(height: 8),
                    Text('OVERLINE 11 SEMIBOLD', style: AppTextStyles.overline),
                    const SizedBox(height: 8),
                    Text('1.250.000 ₫', style: AppTextStyles.money),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Buttons Demo
              PrimaryButton(
                label: 'Lưu khoản chi (Primary)',
                icon: const Icon(Icons.check_rounded, color: Colors.white, size: 20),
                onPressed: () => AppToast.showSuccess(context, 'Đã lưu khoản chi!'),
              ),
              const SizedBox(height: 12),
              SecondaryButton(
                label: 'Chụp lại ảnh (Secondary)',
                icon: const Icon(Icons.refresh_rounded, size: 20),
                onPressed: () => AppToast.show(context, message: 'Nhấn Chụp lại'),
              ),
              const SizedBox(height: 8),
              GhostButton(
                label: 'Để sau (Ghost)',
                onPressed: () {},
              ),
              const SizedBox(height: 20),

              // Money Field Demo
              Text('MoneyField:', style: AppTextStyles.captionMedium),
              const SizedBox(height: 8),
              MoneyField(
                initialAmount: _moneyAmount,
                onAmountChanged: (amt) {
                  setState(() => _moneyAmount = amt);
                },
              ),
              const SizedBox(height: 20),

              // Glass Text Fields Demo
              const GlassTextField(
                labelText: 'Tên món đồ',
                hintText: 'Nhập tên món đồ...',
                prefixIcon: Icon(Icons.edit_outlined, size: 20),
              ),
              const SizedBox(height: 12),
              const GlassTextField(
                labelText: 'Trạng thái lỗi',
                hintText: 'Vui lòng kiểm tra lại...',
                errorText: 'Vui lòng nhập số tiền hợp lệ',
              ),
              const SizedBox(height: 20),

              // Category Chips Demo
              Text('Danh mục chi tiêu:', style: AppTextStyles.captionMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppConstants.categories.map((cat) {
                  return CategoryChip(
                    label: cat,
                    isSelected: _selectedCategory == cat,
                    onSelected: (selected) {
                      if (selected) setState(() => _selectedCategory = cat);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              // SyncBadges Demo
              Text('SyncBadge states:', style: AppTextStyles.captionMedium),
              const SizedBox(height: 8),
              const Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SyncBadge(state: SyncBadgeState.synced),
                  SyncBadge(state: SyncBadgeState.pending),
                  SyncBadge(state: SyncBadgeState.syncing),
                  SyncBadge(state: SyncBadgeState.failed),
                ],
              ),
              const SizedBox(height: 20),

              // MonthPicker Demo
              Center(
                child: MonthPicker(
                  selectedMonth: _selectedMonth,
                  onMonthChanged: (m) => setState(() => _selectedMonth = m),
                ),
              ),
              const SizedBox(height: 20),

              // SectionHeader & ExpenseTiles Demo
              SectionHeader(
                title: 'Hôm nay, 11/11/2026',
                totalAmountVnd: _moneyAmount + 85000,
              ),
              ExpenseTile(
                title: 'Cà phê sáng',
                amountVnd: 45000,
                category: 'Ăn uống',
                timeFormatted: '08:30',
                syncState: SyncBadgeState.synced,
                onTap: () {},
              ),
              ExpenseTile(
                title: 'Đổ xăng xe máy',
                amountVnd: 85000,
                category: 'Đi lại',
                timeFormatted: '09:15',
                syncState: SyncBadgeState.pending,
                onTap: () {},
              ),
              const SizedBox(height: 20),

              // Dialog & Toast Actions
              Row(
                children: [
                  Expanded(
                    child: SecondaryButton(
                      label: 'Mở ConfirmDialog',
                      height: 48,
                      onPressed: () async {
                        final res = await ConfirmDialog.show(
                          context,
                          title: 'Xóa khoản chi này?',
                          message: 'Hành động này không thể hoàn tác.',
                          confirmText: 'Xóa',
                          isDestructive: true,
                        );
                        if (res == true && context.mounted) {
                          AppToast.showError(context, 'Đã xóa khoản chi');
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Empty State Demo
              const EmptyState(
                title: 'Chưa có khoản chi nào',
                subtitle: 'Chụp ảnh món đồ bạn vừa mua để bắt đầu ghi chép.',
                actionLabel: 'Chụp món đồ đầu tiên',
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
      bottomNavigationBar: FloatingGlassTabBar(
        currentIndex: _currentTabIndex,
        onTabSelected: (idx) => setState(() => _currentTabIndex = idx),
        onCameraTap: () => AppToast.show(context, message: 'Nhấn nút Chụp'),
      ),
    );
  }
}

