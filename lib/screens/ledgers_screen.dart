import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/ledger_queries.dart';
import '../data/local_db.dart';
import '../data/settings_store.dart';
import '../models/activity_log.dart';
import '../models/expense.dart';
import '../models/ledger.dart';
import '../services/auth_service.dart';
import '../services/ledger_service.dart';
import '../services/sync_engine.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';
import '../theme/text_styles.dart';
import '../utils/date_format.dart';
import '../utils/money_format.dart';
import '../widgets/app_avatar_button.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

/// Nhóm Tab Screen (G12.4).
/// Title "Nhóm & sổ chi tiêu" with top-right Avatar button.
/// Two prominent buttons: "Tạo sổ mới" and "Nhập mã mời".
/// Card "Cần xử lý" for the owner with total pending delete requests count, opening the list.
/// Below: one card per ledger (personal first showing "Cá nhân" without role; shared with name, x/5 members, role, monthly total, pending badge, last activity time).
/// Empty state when only personal ledger exists: short explanation, buttons "Tạo nhóm trọ" and "Nhập mã mời".
class LedgersScreen extends ConsumerWidget {
  const LedgersScreen({super.key});

  void _showCreateLedgerDialog(BuildContext context, WidgetRef ref, {String? defaultHint}) {
    final textController = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Tạo sổ chi tiêu nhóm mới',
          style: AppTextStyles.heading.copyWith(
            fontWeight: FontWeight.bold,
            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tên sổ (tối đa 50 ký tự, tối đa 5 thành viên):',
              style: AppTextStyles.bodyMedium.copyWith(
                color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: textController,
              autofocus: true,
              maxLength: 50,
              decoration: InputDecoration(
                hintText: defaultHint ?? 'Ví dụ: Phòng trọ, Gia đình, Bạn bè',
                filled: true,
                fillColor: isDark ? Colors.black.withValues(alpha: 0.2) : Colors.grey.shade100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(60, 44)),
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(
              'Hủy',
              style: TextStyle(
                color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isDark ? AppColors.darkAccent : AppColors.lightAccent,
              foregroundColor: Colors.white,
              minimumSize: const Size(80, 44),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              final name = textController.text.trim();
              if (name.isEmpty) {
                AppToast.showError(context, 'Vui lòng nhập tên sổ');
                return;
              }
              Navigator.pop(dialogCtx);

              final user = ref.read(authStateProvider).value;
              if (user == null) {
                AppToast.showError(context, 'Vui lòng đăng nhập để tạo sổ nhóm');
                return;
              }

              try {
                final ledgerService = ref.read(ledgerServiceProvider);
                final newLedger = await ledgerService.createSharedLedger(
                  name: name,
                  ownerUid: user.uid,
                  ownerName: user.displayName ?? 'Trưởng sổ',
                );

                await ref.read(activeLedgerIdProvider.notifier).setLedgerId(newLedger.id);
                ref.invalidate(userLedgersProvider);

                if (context.mounted) {
                  AppToast.showSuccess(context, 'Đã tạo sổ "${newLedger.name}"');
                  // G12.6: "Tạo sổ mới" asks only for the name and opens the new ledger detail
                  context.push('/ledgers/${newLedger.id}');
                }
              } catch (e) {
                if (context.mounted) {
                  AppToast.showError(context, 'Không thể tạo sổ: $e');
                }
              }
            },
            child: const Text('Tạo sổ'),
          ),
        ],
      ),
    );
  }

  void _showPendingRequestsSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _OwnerPendingRequestsSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeId = ref.watch(activeLedgerIdProvider);
    final userLedgersAsync = ref.watch(userLedgersProvider);
    final totalPendingOwnerAsync = ref.watch(totalOwnerPendingDeleteRequestsProvider);
    final user = ref.watch(authStateProvider).value;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ledgers = userLedgersAsync.value ?? [];

    final personalLedgers = ledgers.where((l) => l.isPersonal).toList();
    final sharedLedgers = ledgers.where((l) => l.isShared).toList();
    final hasOnlyPersonal = sharedLedgers.isEmpty;

    final totalPendingOwner = totalPendingOwnerAsync.value ?? 0;
    // R3 c: Bottom padding = floating tab bar height (88) + safe area + 16
    final bottomPadding = 88.0 + MediaQuery.of(context).padding.bottom + 16.0;

    return Scaffold(
      extendBody: true,
      body: GradientBackground(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () async {
              final settings = ref.read(settingsProvider);
              if (user != null) {
                await ref.read(syncEngineProvider).syncNow(
                      user: user,
                      settings: settings,
                      isManual: true,
                      onSyncSuccess: (ts) {
                        ref.read(settingsProvider.notifier).setLastSyncAt(ts);
                      },
                    );
              }
              ref.invalidate(userLedgersProvider);
            },
            child: ListView(
              key: const PageStorageKey('nhom_tab_list'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(20, 16, 20, bottomPadding),
            children: [
              // Top Bar: Title "Nhóm & sổ chi tiêu" & Top-right Avatar Button (G12.2, G12.4)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Nhóm & sổ chi tiêu',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.title.copyWith(
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const AppAvatarButton(),
                ],
              ),
              const SizedBox(height: 16),

              // Two prominent buttons: "Tạo sổ mới" and "Nhập mã mời" (G12.4)
              Row(
                children: [
                  Expanded(
                    child: PrimaryButton(
                      label: 'Tạo sổ mới',
                      icon: const Icon(Icons.add_rounded, size: 20, color: Colors.white),
                      onPressed: () => _showCreateLedgerDialog(context, ref),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        side: BorderSide(
                          color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                          width: 1.5,
                        ),
                      ),
                      onPressed: () => context.push('/ledgers/join'),
                      icon: Icon(
                        Icons.vpn_key_outlined,
                        size: 20,
                        color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                      ),
                      label: Text(
                        'Nhập mã mời',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Card "Cần xử lý" for the owner with total pending delete requests count (G12.4)
              if (totalPendingOwner > 0) ...[
                GlassCard(
                  onTap: () => _showPendingRequestsSheet(context, ref),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: (isDark ? AppColors.darkDanger : AppColors.lightDanger).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.warning_amber_rounded,
                          color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cần xử lý',
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.bold,
                                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$totalPendingOwner yêu cầu xóa đang chờ bạn duyệt',
                              style: AppTextStyles.caption.copyWith(
                                color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$totalPendingOwner',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: isDark ? Colors.white38 : Colors.black26,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Section header
              Text(
                'Danh sách sổ (${ledgers.length})',
                style: AppTextStyles.heading.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                ),
              ),
              const SizedBox(height: 12),

              // 1. Personal ledger ALWAYS listed first with "Cá nhân" and NO role label (G12.4)
              if (personalLedgers.isEmpty)
                _buildLedgerCard(
                  context: context,
                  ref: ref,
                  ledger: Ledger.personal(
                    uid: user?.uid ?? '',
                    displayName: user?.displayName ?? 'Tôi',
                  ),
                  isActive: activeId.isEmpty || activeId.startsWith('personal_'),
                  isDark: isDark,
                  currentUid: user?.uid ?? '',
                  isPersonalFirst: true,
                )
              else
                ...personalLedgers.map(
                  (l) => _buildLedgerCard(
                    context: context,
                    ref: ref,
                    ledger: l,
                    isActive: activeId == l.id,
                    isDark: isDark,
                    currentUid: user?.uid ?? '',
                    isPersonalFirst: true,
                  ),
                ),

              // 2. Shared ledgers
              ...sharedLedgers.map(
                (l) => _buildLedgerCard(
                  context: context,
                  ref: ref,
                  ledger: l,
                  isActive: activeId == l.id,
                  isDark: isDark,
                  currentUid: user?.uid ?? '',
                  isPersonalFirst: false,
                ),
              ),

              // Empty state when only the personal ledger exists (G12.4)
              if (hasOnlyPersonal) ...[
                const SizedBox(height: 16),
                GlassCard(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    children: [
                      Icon(
                        Icons.groups_outlined,
                        size: 48,
                        color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Chưa có sổ nhóm nào',
                        style: AppTextStyles.heading.copyWith(
                          fontWeight: FontWeight.bold,
                          color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Tạo nhóm chi tiêu chung cho phòng trọ, gia đình, hoặc chuyến đi để cùng quản lý minh bạch.',
                        style: AppTextStyles.caption.copyWith(
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () => _showCreateLedgerDialog(context, ref, defaultHint: 'Ví dụ: Phòng trọ 302'),
                              icon: const Icon(Icons.home_work_outlined, size: 18),
                              label: const Text('Tạo nhóm trọ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () => context.push('/ledgers/join'),
                              icon: const Icon(Icons.vpn_key_outlined, size: 18),
                              label: const Text('Nhập mã mời', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          ),
        ),
      ),
    );
  }

  Widget _buildLedgerCard({
    required BuildContext context,
    required WidgetRef ref,
    required Ledger ledger,
    required bool isActive,
    required bool isDark,
    required String currentUid,
    required bool isPersonalFirst,
  }) {
    final isShared = ledger.isShared;
    final isOwner = isShared && ledger.isOwner(currentUid);
    final roleName = isOwner ? 'Trưởng sổ' : 'Thành viên';

    final monthTotalAsync = ref.watch(ledgerMonthTotalProvider(ledger.id));
    final pendingCountAsync = ref.watch(ledgerPendingRequestsProvider(ledger.id));
    final lastActivityAsync = ref.watch(ledgerLastActivityTimeProvider(ledger.id));

    final pendingCount = (isOwner && pendingCountAsync.hasValue) ? (pendingCountAsync.value?.length ?? 0) : 0;
    final lastTimeMs = lastActivityAsync.value ?? ledger.updatedAt.millisecondsSinceEpoch;
    final lastActivityStr = AppDateFormat.formatDateTime(lastTimeMs);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        borderRadius: 20,
        padding: const EdgeInsets.all(16),
        onTap: () => context.push('/ledgers/${ledger.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Icon
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isDark
                        ? (isShared ? Colors.indigo.shade900 : Colors.blueGrey.shade800)
                        : (isShared ? Colors.blue.shade50 : Colors.grey.shade100),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isShared ? Icons.people_alt_outlined : Icons.person_outline_rounded,
                    size: 22,
                    color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                  ),
                ),
                const SizedBox(width: 14),
                // Title and badges
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              ledger.name,
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.bold,
                                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isActive) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: (isDark ? AppColors.darkSuccess : AppColors.lightSuccess).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: isDark ? AppColors.darkSuccess : AppColors.lightSuccess,
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                'Đang dùng',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? AppColors.darkSuccess : AppColors.lightSuccess,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      // Subtitle: "Cá nhân" (no role label) or "x/5 thành viên · Role"
                      if (!isShared)
                        Text(
                          'Cá nhân',
                          style: AppTextStyles.caption.copyWith(
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                          ),
                        )
                      else
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 2,
                          children: [
                            Text(
                              '${ledger.memberCount}/5 thành viên',
                              style: AppTextStyles.caption.copyWith(
                                color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                              ),
                            ),
                            Container(
                              width: 3,
                              height: 3,
                              decoration: BoxDecoration(
                                color: isDark ? Colors.white30 : Colors.black26,
                                shape: BoxShape.circle,
                              ),
                            ),
                            Text(
                              roleName,
                              style: AppTextStyles.caption.copyWith(
                                fontWeight: FontWeight.w600,
                                color: isOwner
                                    ? (isDark ? AppColors.darkWarning : AppColors.lightWarning)
                                    : (isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                // Pending badge for owner if any
                if (pendingCount > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$pendingCount yêu cầu',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),

            // Card Bottom: This month's total & Last activity time (G12.4)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Chi tiêu tháng này',
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 11,
                          color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      monthTotalAsync.when(
                        data: (tot) => Text(
                          MoneyFormat.format(tot),
                          style: AppTextStyles.bodyMedium.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                          ),
                        ),
                        loading: () => const Text('...', style: TextStyle(fontSize: 12)),
                        error: (_, _) => const Text('0 ₫', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Hoạt động gần nhất',
                        textAlign: TextAlign.end,
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 11,
                          color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        lastActivityStr,
                        textAlign: TextAlign.end,
                        style: AppTextStyles.caption.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet displaying all pending delete requests across all ledgers owned by user (G12.4).
class _OwnerPendingRequestsSheet extends ConsumerWidget {
  const _OwnerPendingRequestsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requestsAsync = ref.watch(allOwnerPendingRequestsProvider);
    final user = ref.watch(authStateProvider).value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glassTheme = Theme.of(context).extension<GlassTheme>() ?? GlassTheme.light;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF0F172A).withValues(alpha: 0.95)
              : Colors.white.withValues(alpha: 0.95),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: glassTheme.shadows,
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Yêu cầu xóa cần xử lý',
                    style: AppTextStyles.heading.copyWith(fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: requestsAsync.when(
                  data: (requests) {
                    if (requests.isEmpty) {
                      return const Center(
                        child: Text('Không còn yêu cầu nào cần xử lý.'),
                      );
                    }
                    return ListView.separated(
                      itemCount: requests.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (ctx, index) {
                        final exp = requests[index];
                        final reqTime = exp.deleteRequest != null
                            ? AppDateFormat.formatDateTime(exp.deleteRequest!.at.millisecondsSinceEpoch)
                            : '';
                        final reqName = exp.deleteRequest?.byName ?? 'Thành viên';

                        return GlassCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 50,
                                      height: 50,
                                      child: _buildThumbnail(exp),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          exp.title,
                                          style: AppTextStyles.bodyMedium.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          MoneyFormat.format(exp.amountVnd),
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                                          ),
                                        ),
                                        Text(
                                          'Bởi $reqName · $reqTime',
                                          style: AppTextStyles.caption.copyWith(
                                            fontSize: 11,
                                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(70, 36),
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                    ),
                                    onPressed: () async {
                                      final repo = ref.read(expenseRepositoryProvider);
                                      await repo.clearDeleteRequest(exp.id);
                                      if (exp.ledgerId != null) {
                                        final log = ActivityLog.create(
                                          ledgerId: exp.ledgerId!,
                                          actorUid: user?.uid ?? '',
                                          actorName: user?.displayName ?? 'Trưởng sổ',
                                          action: 'delete_reject',
                                          expenseId: exp.id,
                                          title: exp.title,
                                          amountVnd: exp.amountVnd,
                                        );
                                        final db = await LocalDb.database;
                                        await db.insert(LocalDb.tableActivityLogs, log.toMap());
                                      }
                                      ref.invalidate(allOwnerPendingRequestsProvider);
                                      ref.invalidate(totalOwnerPendingDeleteRequestsProvider);
                                    },
                                    child: const Text('Giữ lại'),
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.redAccent,
                                      foregroundColor: Colors.white,
                                      minimumSize: const Size(70, 36),
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                    ),
                                    onPressed: () async {
                                      final repo = ref.read(expenseRepositoryProvider);
                                      if (exp.ledgerId != null) {
                                        final log = ActivityLog.create(
                                          ledgerId: exp.ledgerId!,
                                          actorUid: user?.uid ?? '',
                                          actorName: user?.displayName ?? 'Trưởng sổ',
                                          action: 'delete_approve',
                                          expenseId: exp.id,
                                          title: exp.title,
                                          amountVnd: exp.amountVnd,
                                        );
                                        final db = await LocalDb.database;
                                        await db.insert(LocalDb.tableActivityLogs, log.toMap());
                                      }
                                      await repo.softDelete(exp.id);
                                      ref.invalidate(allOwnerPendingRequestsProvider);
                                      ref.invalidate(totalOwnerPendingDeleteRequestsProvider);
                                    },
                                    child: const Text('Xóa hẳn'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator.adaptive()),
                  error: (e, _) => Center(child: Text('Lỗi: $e')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnail(Expense exp) {
    if (exp.localThumbPath != null && File(exp.localThumbPath!).existsSync()) {
      return Image.file(File(exp.localThumbPath!), fit: BoxFit.cover);
    }
    if (exp.localImagePath != null && File(exp.localImagePath!).existsSync()) {
      return Image.file(File(exp.localImagePath!), fit: BoxFit.cover);
    }
    if (exp.thumbUrl != null && exp.thumbUrl!.isNotEmpty) {
      return Image.network(exp.thumbUrl!, fit: BoxFit.cover);
    }
    if (exp.imageUrl != null && exp.imageUrl!.isNotEmpty) {
      return Image.network(exp.imageUrl!, fit: BoxFit.cover);
    }
    return Container(
      color: Colors.grey.withValues(alpha: 0.2),
      child: const Icon(Icons.receipt_long_rounded, color: Colors.grey),
    );
  }
}
