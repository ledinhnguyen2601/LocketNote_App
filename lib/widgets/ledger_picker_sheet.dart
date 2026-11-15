import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/expense_providers.dart';
import '../data/ledger_queries.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';
import '../theme/text_styles.dart';

class LedgerPickerSheet extends ConsumerStatefulWidget {
  const LedgerPickerSheet({super.key});

  @override
  ConsumerState<LedgerPickerSheet> createState() => _LedgerPickerSheetState();
}

class _LedgerPickerSheetState extends ConsumerState<LedgerPickerSheet> {

  @override
  Widget build(BuildContext context) {
    final activeId = ref.watch(activeLedgerIdProvider);
    final userLedgersAsync = ref.watch(userLedgersProvider);
    final user = ref.watch(authStateProvider).value;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glassTheme = Theme.of(context).extension<GlassTheme>() ?? GlassTheme.light;

    final ledgers = userLedgersAsync.value ?? [];

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.92)
                : Colors.white.withValues(alpha: 0.92),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(
              color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.05),
              width: 1,
            ),
            boxShadow: glassTheme.shadows,
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Chọn sổ chi tiêu',
                      style: AppTextStyles.heading.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(context),
                      tooltip: 'Đóng',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // List of ledgers
                if (userLedgersAsync.isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator.adaptive()),
                  )
                else ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: ledgers.isNotEmpty ? ledgers.length : 1,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        if (ledgers.isEmpty) {
                          // Render fallback personal ledger
                          final fallbackId = user != null ? 'personal_${user.uid}' : '';
                          return _buildLedgerTile(
                            id: fallbackId,
                            name: 'Sổ cá nhân',
                            isShared: false,
                            memberCount: 1,
                            role: '',
                            isSelected: activeId == fallbackId,
                            isDark: isDark,
                          );
                        }
                        final item = ledgers[index];
                        final role = item.isShared
                            ? (user != null && item.isOwner(user.uid) ? 'Trưởng sổ' : 'Thành viên')
                            : '';
                        return _buildLedgerTile(
                          id: item.id,
                          name: item.name,
                          isShared: item.isShared,
                          memberCount: item.memberCount,
                          role: role,
                          isSelected: activeId == item.id,
                          isDark: isDark,
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                const Divider(height: 1),
                const SizedBox(height: 16),
                // Single action link: Quản lý nhóm (G12.3)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    ref.read(homeTabIndexProvider.notifier).setIndex(3);
                  },
                  icon: Icon(
                    Icons.groups_rounded,
                    size: 20,
                    color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                  ),
                  label: Text(
                    'Quản lý nhóm',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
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

  Widget _buildLedgerTile({
    required String id,
    required String name,
    required bool isShared,
    required int memberCount,
    required String role,
    required bool isSelected,
    required bool isDark,
  }) {
    return Material(
      color: isSelected
          ? (isDark
              ? AppColors.darkAccent.withValues(alpha: 0.15)
              : AppColors.lightAccent.withValues(alpha: 0.1))
          : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          await ref.read(activeLedgerIdProvider.notifier).setLedgerId(id);
          if (mounted) Navigator.pop(context);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isDark
                      ? (isShared ? Colors.indigo.shade900 : Colors.blueGrey.shade800)
                      : (isShared ? Colors.blue.shade50 : Colors.grey.shade100),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isShared ? Icons.people_alt_outlined : Icons.person_outline_rounded,
                  size: 20,
                  color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    if (isShared && role.isNotEmpty)
                      Row(
                        children: [
                          Text(
                            '$memberCount/5 thành viên',
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 12,
                              color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            width: 3,
                            height: 3,
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white30 : Colors.black26,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            role,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: role == 'Trưởng sổ'
                                  ? (isDark ? AppColors.darkWarning : AppColors.lightWarning)
                                  : (isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_circle_rounded,
                  color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                  size: 22,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
