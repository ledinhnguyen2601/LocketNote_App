import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/expense_providers.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';
import '../theme/text_styles.dart';
import 'ledger_picker_sheet.dart';

class LedgerSwitcherChip extends ConsumerWidget {
  const LedgerSwitcherChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeLedgerAsync = ref.watch(activeLedgerProvider);
    final pendingCountAsync = ref.watch(activePendingDeleteRequestsCountProvider);
    final user = ref.watch(authStateProvider).value;

    final ledger = activeLedgerAsync.value;
    final isShared = ledger?.isShared ?? false;
    final displayName = ledger?.name.isNotEmpty == true
        ? ledger!.name
        : (isShared ? 'Sổ nhóm' : 'Sổ cá nhân');

    final isOwner = user != null && (ledger?.isOwner(user.uid) ?? false);
    final pendingCount = (isOwner && pendingCountAsync.hasValue)
        ? (pendingCountAsync.value ?? 0)
        : 0;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glassTheme =
        Theme.of(context).extension<GlassTheme>() ?? GlassTheme.light;

    return Semantics(
      button: true,
      label: 'Sổ chi tiêu: $displayName',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => const LedgerPickerSheet(),
            );
          },
          borderRadius: BorderRadius.circular(999),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: glassTheme.fillColor.withValues(alpha: isDark ? 0.45 : 0.65),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.15)
                        : Colors.white.withValues(alpha: 0.7),
                    width: 1,
                  ),
                  boxShadow: glassTheme.shadows,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isShared
                          ? Icons.people_alt_outlined
                          : Icons.person_outline_rounded,
                      size: 17,
                      color: isDark
                          ? AppColors.darkAccent
                          : AppColors.lightAccent,
                    ),
                    const SizedBox(width: 7),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 150),
                      child: Text(
                        displayName,
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.lightTextPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (pendingCount > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.darkDanger
                              : AppColors.lightDanger,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$pendingCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 4),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
