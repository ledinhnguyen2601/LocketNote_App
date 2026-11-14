import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/expense_providers.dart';
import '../models/ledger.dart';
import '../services/auth_service.dart';
import '../services/ledger_service.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../widgets/app_toast.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

class LedgersScreen extends ConsumerWidget {
  const LedgersScreen({super.key});

  void _showCreateLedgerDialog(BuildContext context, WidgetRef ref) {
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
                hintText: 'Ví dụ: Chi tiêu gia đình',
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
                AppToast.showError(context, 'Vui lòng đăng nhập');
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

                if (context.mounted) {
                  AppToast.showSuccess(context, 'Đã tạo sổ "${newLedger.name}"');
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeId = ref.watch(activeLedgerIdProvider);
    final userLedgersAsync = ref.watch(userLedgersProvider);
    final user = ref.watch(authStateProvider).value;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ledgers = userLedgersAsync.value ?? [];

    final personalLedgers = ledgers.where((l) => l.isPersonal).toList();
    final sharedLedgers = ledgers.where((l) => l.isShared).toList();

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Quản lý sổ chi tiêu'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.vpn_key_outlined),
            tooltip: 'Nhập mã mời',
            onPressed: () => context.push('/ledgers/join'),
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Tạo sổ mới',
            onPressed: () => _showCreateLedgerDialog(context, ref),
          ),
        ],
      ),
      body: GradientBackground(
        child: SafeArea(
          child: userLedgersAsync.isLoading
              ? const Center(child: CircularProgressIndicator.adaptive())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  children: [
                    // Personal Ledgers Section
                    _buildSectionTitle(context, 'SỔ CÁ NHÂN', isDark),
                    const SizedBox(height: 8),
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
                        ),
                      ),

                    const SizedBox(height: 24),

                    // Shared Ledgers Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildSectionTitle(context, 'SỔ NHÓM (${sharedLedgers.length})', isDark),
                        TextButton.icon(
                          onPressed: () => _showCreateLedgerDialog(context, ref),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Tạo sổ', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (sharedLedgers.isEmpty)
                      GlassCard(
                        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                        child: Column(
                          children: [
                            Icon(
                              Icons.groups_outlined,
                              size: 44,
                              color: isDark ? Colors.white30 : Colors.black26,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Chưa có sổ nhóm nào',
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.lightTextSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tạo sổ nhóm hoặc nhập mã mời để cùng chi tiêu với bạn bè, người thân',
                              style: AppTextStyles.caption.copyWith(
                                color: isDark
                                    ? AppColors.darkTextTertiary
                                    : AppColors.lightTextTertiary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      )
                    else
                      ...sharedLedgers.map(
                        (l) => _buildLedgerCard(
                          context: context,
                          ref: ref,
                          ledger: l,
                          isActive: activeId == l.id,
                          isDark: isDark,
                          currentUid: user?.uid ?? '',
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(BuildContext context, String title, bool isDark) {
    return Text(
      title,
      style: AppTextStyles.caption.copyWith(
        fontWeight: FontWeight.bold,
        letterSpacing: 1.1,
        color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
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
  }) {
    final isOwner = ledger.isOwner(currentUid);
    final roleName = isOwner ? 'Trưởng sổ' : 'Thành viên';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: isDark
                        ? (ledger.isShared ? Colors.indigo.shade900 : Colors.blueGrey.shade800)
                        : (ledger.isShared ? Colors.blue.shade50 : Colors.grey.shade100),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    ledger.isShared ? Icons.people_alt_outlined : Icons.person_outline_rounded,
                    size: 22,
                    color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                  ),
                ),
                const SizedBox(width: 14),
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
                                color: isDark
                                    ? AppColors.darkTextPrimary
                                    : AppColors.lightTextPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isActive) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: (isDark ? AppColors.darkSuccess : AppColors.lightSuccess)
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isDark ? AppColors.darkSuccess : AppColors.lightSuccess,
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                'Đang dùng',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? AppColors.darkSuccess : AppColors.lightSuccess,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (ledger.isShared) ...[
                            Text(
                              '${ledger.memberCount}/5 thành viên',
                              style: AppTextStyles.caption.copyWith(
                                color: isDark
                                    ? AppColors.darkTextTertiary
                                    : AppColors.lightTextTertiary,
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
                          ],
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
              ],
            ),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (!isActive)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    ),
                    onPressed: () async {
                      await ref.read(activeLedgerIdProvider.notifier).setLedgerId(ledger.id);
                      if (context.mounted) {
                        AppToast.showSuccess(context, 'Đã chuyển sang sổ "${ledger.name}"');
                      }
                    },
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                    label: const Text('Chọn dùng', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                if (ledger.isShared) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => context.push('/ledgers/${ledger.id}/members'),
                    icon: const Icon(Icons.people_outline_rounded, size: 16),
                    label: const Text('Thành viên', style: TextStyle(fontSize: 12)),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => context.push('/ledgers/${ledger.id}/logs'),
                    icon: const Icon(Icons.history_rounded, size: 16),
                    label: const Text('Lịch sử', style: TextStyle(fontSize: 12)),
                  ),
                  if (isOwner && ledger.memberCount < 5) ...[
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => context.push('/ledgers/${ledger.id}/invite'),
                      icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                      label: const Text('Mời', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
