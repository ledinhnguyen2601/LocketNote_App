import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/expense_providers.dart';
import '../models/ledger.dart';
import '../services/auth_service.dart';
import '../services/ledger_service.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/date_format.dart';
import '../widgets/app_toast.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

class LedgerMembersScreen extends ConsumerStatefulWidget {
  final String ledgerId;

  const LedgerMembersScreen({super.key, required this.ledgerId});

  @override
  ConsumerState<LedgerMembersScreen> createState() => _LedgerMembersScreenState();
}

class _LedgerMembersScreenState extends ConsumerState<LedgerMembersScreen> {
  Ledger? _ledger;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadLedger();
  }

  Future<void> _loadLedger() async {
    setState(() => _isLoading = true);
    final ledgerService = ref.read(ledgerServiceProvider);
    final l = await ledgerService.getLedgerById(widget.ledgerId);
    if (mounted) {
      setState(() {
        _ledger = l;
        _isLoading = false;
      });
    }
  }

  Future<void> _handleLeaveLedger() async {
    final user = ref.read(authStateProvider).value;
    if (user == null || _ledger == null) return;

    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Rời khỏi sổ chi tiêu?',
      message: 'Bạn sẽ không thể xem hoặc ghi nhận chi tiêu trong sổ "${_ledger!.name}" nữa.',
      confirmText: 'Rời sổ',
      cancelText: 'Ở lại',
      isDestructive: true,
    );

    if (confirmed == true && mounted) {
      try {
        final ledgerService = ref.read(ledgerServiceProvider);
        await ledgerService.leaveLedger(
          ledgerId: _ledger!.id,
          uid: user.uid,
          userName: user.displayName ?? 'Thành viên',
        );

        // Switch to personal ledger if active ledger was this one
        final activeId = ref.read(activeLedgerIdProvider);
        if (activeId == _ledger!.id) {
          await ref.read(activeLedgerIdProvider.notifier).resetToPersonal();
        }

        if (mounted) {
          AppToast.showSuccess(context, 'Đã rời khỏi sổ "${_ledger!.name}"');
          context.pop();
        }
      } catch (e) {
        if (mounted) {
          AppToast.showError(context, 'Lỗi khi rời sổ: $e');
        }
      }
    }
  }

  Future<void> _handleTransferOwnership(String targetUid, String targetName) async {
    final user = ref.read(authStateProvider).value;
    if (user == null || _ledger == null) return;

    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Chuyển quyền trưởng sổ?',
      message: 'Bạn sẽ chuyển quyền trưởng sổ cho $targetName. Bạn sẽ trở thành thành viên thông thường.',
      confirmText: 'Chuyển quyền',
      cancelText: 'Hủy',
    );

    if (confirmed == true && mounted) {
      try {
        final ledgerService = ref.read(ledgerServiceProvider);
        await ledgerService.transferOwnership(
          ledgerId: _ledger!.id,
          currentOwnerUid: user.uid,
          currentOwnerName: user.displayName ?? 'Trưởng sổ',
          newOwnerUid: targetUid,
          newOwnerName: targetName,
        );

        if (mounted) {
          AppToast.showSuccess(context, 'Đã chuyển quyền trưởng sổ cho $targetName');
          await _loadLedger();
        }
      } catch (e) {
        if (mounted) {
          AppToast.showError(context, 'Không thể chuyển quyền: $e');
        }
      }
    }
  }

  Future<void> _handleRemoveMember(String targetUid, String targetName) async {
    final user = ref.read(authStateProvider).value;
    if (user == null || _ledger == null) return;

    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Xóa thành viên khỏi sổ?',
      message: 'Thành viên $targetName sẽ không thể truy cập vào sổ "${_ledger!.name}" nữa.',
      confirmText: 'Xóa',
      cancelText: 'Hủy',
      isDestructive: true,
    );

    if (confirmed == true && mounted) {
      try {
        final ledgerService = ref.read(ledgerServiceProvider);
        await ledgerService.removeMember(
          ledgerId: _ledger!.id,
          ownerUid: user.uid,
          targetUid: targetUid,
          targetName: targetName,
        );

        if (mounted) {
          AppToast.showSuccess(context, 'Đã xóa $targetName khỏi sổ');
          await _loadLedger();
        }
      } catch (e) {
        if (mounted) {
          AppToast.showError(context, 'Không thể xóa thành viên: $e');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).value;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_isLoading) {
      return Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
        body: const GradientBackground(
          child: Center(child: CircularProgressIndicator.adaptive()),
        ),
      );
    }

    if (_ledger == null) {
      return Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
        body: GradientBackground(
          child: Center(
            child: Text(
              'Không tìm thấy sổ chi tiêu',
              style: TextStyle(
                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
              ),
            ),
          ),
        ),
      );
    }

    final isOwner = user != null && _ledger!.isOwner(user.uid);
    final memberUids = _ledger!.memberUids;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Thành viên trong sổ'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded),
            tooltip: 'Lịch sử hoạt động',
            onPressed: () {
              context.push('/ledgers/${_ledger!.id}/logs');
            },
          ),
        ],
      ),
      body: GradientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              // Ledger Overview Card
              GlassCard(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: (isDark ? AppColors.darkAccent : AppColors.lightAccent)
                            .withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.groups_rounded,
                        size: 26,
                        color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _ledger!.name,
                            style: AppTextStyles.heading.copyWith(
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? AppColors.darkTextPrimary
                                  : AppColors.lightTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${_ledger!.memberCount}/5 thành viên • Tạo ngày ${AppDateFormat.formatDate(_ledger!.createdAt.millisecondsSinceEpoch)}',
                            style: AppTextStyles.caption.copyWith(
                              color: isDark
                                  ? AppColors.darkTextTertiary
                                  : AppColors.lightTextTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Members List Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'DANH SÁCH THÀNH VIÊN',
                    style: AppTextStyles.caption.copyWith(
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                      color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                    ),
                  ),
                  if (isOwner && _ledger!.memberCount < 5)
                    TextButton.icon(
                      onPressed: () => context.push('/ledgers/${_ledger!.id}/invite'),
                      icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                      label: const Text('Mời thêm', style: TextStyle(fontSize: 12)),
                    ),
                ],
              ),
              const SizedBox(height: 8),

              // Members List
              GlassCard(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: memberUids.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final uid = memberUids[index];
                    final member = _ledger!.members[uid];
                    final name = member?.name ?? (uid == _ledger!.ownerUid ? 'Trưởng sổ' : 'Thành viên');
                    final isMemberOwner = member?.isOwner ?? (uid == _ledger!.ownerUid);
                    final isSelf = user != null && user.uid == uid;

                    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: isMemberOwner
                                ? (isDark ? Colors.amber.shade900 : Colors.amber.shade100)
                                : (isDark ? Colors.blueGrey.shade800 : Colors.blue.shade50),
                            child: Text(
                              initial,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: isMemberOwner
                                    ? (isDark ? Colors.amber.shade200 : Colors.amber.shade900)
                                    : (isDark ? AppColors.darkAccent : AppColors.lightAccent),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        name,
                                        style: AppTextStyles.bodyMedium.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: isDark
                                              ? AppColors.darkTextPrimary
                                              : AppColors.lightTextPrimary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (isSelf) ...[
                                      const SizedBox(width: 6),
                                      Text(
                                        '(Tôi)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isMemberOwner ? 'Trưởng sổ' : 'Thành viên',
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 12,
                                    color: isMemberOwner
                                        ? (isDark ? AppColors.darkWarning : AppColors.lightWarning)
                                        : (isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isOwner && !isSelf)
                            PopupMenuButton<String>(
                              icon: Icon(
                                Icons.more_vert_rounded,
                                size: 20,
                                color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                              ),
                              onSelected: (value) {
                                if (value == 'transfer') {
                                  _handleTransferOwnership(uid, name);
                                } else if (value == 'remove') {
                                  _handleRemoveMember(uid, name);
                                }
                              },
                              itemBuilder: (context) => [
                                const PopupMenuItem(
                                  value: 'transfer',
                                  child: Row(
                                    children: [
                                      Icon(Icons.swap_horiz_rounded, size: 18),
                                      SizedBox(width: 8),
                                      Text('Chuyển quyền trưởng sổ'),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'remove',
                                  child: Row(
                                    children: [
                                      Icon(Icons.person_remove_rounded, size: 18, color: Colors.red),
                                      const SizedBox(width: 8),
                                      Text('Xóa khỏi sổ', style: TextStyle(color: Colors.red)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 28),

              // Member Leave Option (for regular members only)
              if (!isOwner && user != null && _ledger!.isMember(user.uid))
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                    side: BorderSide(
                      color: (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                          .withValues(alpha: 0.5),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _handleLeaveLedger,
                  icon: const Icon(Icons.exit_to_app_rounded, size: 18),
                  label: const Text('Rời khỏi sổ này', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
