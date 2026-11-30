import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/ledger_queries.dart';
import '../data/local_db.dart';
import '../models/activity_log.dart';
import '../models/expense.dart';
import '../models/ledger.dart';
import '../services/auth_service.dart';
import '../services/invite_service.dart';
import '../services/ledger_service.dart';
import '../services/sync_engine.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/date_format.dart';
import '../utils/money_format.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

/// Ledger Detail Screen (G12.5).
/// Sections as tabs:
/// (1) Tổng quan: this month's total, per-member totals ("Ai chi bao nhiêu"), "Xem sổ này" button.
/// (2) Thành viên: member list with roles, owner actions ("Mời ra khỏi sổ", "Chuyển quyền trưởng"), member action ("Rời sổ").
/// (3) Yêu cầu xóa: pending requests with photo, owner ("Xóa hẳn", "Giữ lại"), member ("Hủy yêu cầu" on own requests).
/// (4) Lịch sử hoạt động: append-only log with member & action filters.
/// (5) Mời: owner-only invite code screen with 15-minute countdown ring, "Sao chép", "Hủy mã", auto-rotates every 15 min.
class LedgerDetailScreen extends ConsumerStatefulWidget {
  final String ledgerId;
  final int initialTabIndex;

  const LedgerDetailScreen({
    super.key,
    required this.ledgerId,
    this.initialTabIndex = 0,
  });

  @override
  ConsumerState<LedgerDetailScreen> createState() => _LedgerDetailScreenState();
}

class _LedgerDetailScreenState extends ConsumerState<LedgerDetailScreen> with TickerProviderStateMixin {
  TabController? _tabController;
  int _tabCount = 4;
  bool _isOwner = false;
  Ledger? _cachedLedger;

  // Invite state for Tab 5
  InviteInfo? _inviteInfo;
  bool _isInviteLoading = false;
  Timer? _countdownTimer;

  // Filter state for Tab 4 (Lịch sử)
  String? _selectedMemberUid;
  String? _selectedAction;

  // Pull status state (T4)
  bool _isRefreshingPull = false;
  String? _lastPullResultText;

  @override
  void initState() {
    super.initState();
    _initTabs(widget.initialTabIndex);
  }

  void _initTabs([int? preferredIndex]) {
    final user = ref.read(authStateProvider).value;
    final allLedgers = ref.read(userLedgersProvider).value ?? [];
    final currentLedger = allLedgers.where((l) => l.id == widget.ledgerId).firstOrNull;
    _cachedLedger = currentLedger;

    final isOwner = user != null && (currentLedger?.isOwner(user.uid) ?? false);
    _isOwner = isOwner;

    // Owner gets 5 tabs: Tổng quan, Thành viên, Yêu cầu xóa, Lịch sử, Mời
    // Member gets 4 tabs (Mời is hidden)
    final count = isOwner && (currentLedger?.isShared ?? false) ? 5 : 4;
    _tabCount = count;

    final oldIndex = preferredIndex ?? _tabController?.index ?? widget.initialTabIndex;
    _tabController?.dispose();
    final initIdx = oldIndex < count ? oldIndex : (count - 1);
    _tabController = TabController(length: count, vsync: this, initialIndex: initIdx);
    _tabController!.addListener(() {
      if (_tabController!.index == 4 && _inviteInfo == null && !_isInviteLoading) {
        _generateInviteCode();
      }
    });

    if (initIdx == 4) {
      _generateInviteCode();
    }
  }

  @override
  void dispose() {
    _tabController?.dispose();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _generateInviteCode() async {
    _countdownTimer?.cancel();
    setState(() => _isInviteLoading = true);

    final user = ref.read(authStateProvider).value;
    if (user == null) {
      setState(() => _isInviteLoading = false);
      return;
    }

    try {
      final inviteService = ref.read(inviteServiceProvider);
      if (_inviteInfo != null) {
        await inviteService.cancelInviteCode(_inviteInfo!.code);
      }

      final info = await inviteService.generateInviteCode(
        ledgerId: widget.ledgerId,
        ownerUid: user.uid,
      );

      if (mounted) {
        setState(() {
          _inviteInfo = info;
          _isInviteLoading = false;
        });
        _startCountdown();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isInviteLoading = false);
        AppToast.showError(context, 'Không thể tạo mã mời: $e');
      }
    }
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_inviteInfo == null || _inviteInfo!.isExpired) {
        timer.cancel();
        // Auto-regenerate on expiry while screen is open (G5, G12.5)
        _generateInviteCode();
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _handleSelectAsActive(Ledger ledger) async {
    await ref.read(activeLedgerIdProvider.notifier).setLedgerId(ledger.id);
    ref.read(homeTabIndexProvider.notifier).setIndex(1); // Go to Danh sách tab
    if (mounted) {
      AppToast.showSuccess(context, 'Đã chọn sổ "${ledger.name}"');
      Navigator.of(context).pop();
    }
  }

  Future<void> _handleForcePull(Ledger ledger) async {
    final user = ref.read(authStateProvider).value;
    if (user == null || _isRefreshingPull) return;
    setState(() {
      _isRefreshingPull = true;
      _lastPullResultText = null;
    });
    try {
      final received = await ref.read(syncEngineProvider).forcePullLedger(ledger.id, user.uid);
      if (mounted) {
        final msg = 'Đã nhận $received tài liệu từ máy chủ';
        setState(() {
          _isRefreshingPull = false;
          _lastPullResultText = msg;
        });
        AppToast.showSuccess(context, msg);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isRefreshingPull = false);
        AppToast.showError(context, 'Không thể làm mới sổ: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).value;
    final userLedgers = ref.watch(userLedgersProvider).value ?? [];
    final ledger = userLedgers.where((l) => l.id == widget.ledgerId).firstOrNull ?? _cachedLedger;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isOwner = user != null && (ledger?.isOwner(user.uid) ?? false);

    // Update tabs if role changed
    final expectedCount = isOwner && (ledger?.isShared ?? false) ? 5 : 4;
    if (_tabController == null || _tabCount != expectedCount || _isOwner != isOwner) {
      _isOwner = isOwner;
      _tabCount = expectedCount;
      _initTabs(_tabController?.index);
    }

    final title = ledger?.name ?? (widget.ledgerId.startsWith('personal_') ? 'Sổ cá nhân' : 'Chi tiết sổ');
    final primaryText = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final secondaryText = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final headerBg = isDark ? AppColors.darkBgBase : AppColors.lightBgBase;

    return Scaffold(
      backgroundColor: headerBg,
      extendBodyBehindAppBar: false,
      appBar: AppBar(
        backgroundColor: headerBg,
        foregroundColor: primaryText,
        iconTheme: IconThemeData(color: primaryText),
        elevation: 0,
        leading: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: IconButton(
            icon: Icon(Icons.arrow_back_ios_new_rounded, color: primaryText),
            tooltip: 'Quay lại',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: AppTextStyles.heading.copyWith(
                fontWeight: FontWeight.bold,
                color: primaryText,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (ledger != null && ledger.isShared)
              Text(
                '${ledger.memberCount}/5 thành viên · ${isOwner ? "Trưởng sổ" : "Thành viên"}',
                style: AppTextStyles.caption.copyWith(
                  fontSize: 12,
                  color: secondaryText,
                ),
              ),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: isDark ? AppColors.darkAccent : AppColors.lightAccent,
          unselectedLabelColor: secondaryText,
          indicatorColor: isDark ? AppColors.darkAccent : AppColors.lightAccent,
          dividerColor: Colors.transparent,
          indicatorWeight: 3,
          tabs: [
            const Tab(text: 'Tổng quan'),
            const Tab(text: 'Thành viên'),
            const Tab(text: 'Yêu cầu xóa'),
            const Tab(text: 'Lịch sử'),
            if (expectedCount == 5) const Tab(text: 'Mời'),
          ],
        ),
      ),
      body: GradientBackground(
        child: SafeArea(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildOverviewTab(context, ledger, isDark),
              _buildMembersTab(context, ledger, user, isOwner, isDark),
              _buildDeleteRequestsTab(context, ledger, user, isOwner, isDark),
              _buildActivityLogTab(context, ledger, isDark),
              if (expectedCount == 5) _buildInviteTab(context, ledger, isDark),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // TAB 1: TỔNG QUAN (G12.5 §1)
  // ==========================================
  Widget _buildOverviewTab(BuildContext context, Ledger? ledger, bool isDark) {
    if (ledger == null) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }

    final monthTotalAsync = ref.watch(ledgerMonthTotalProvider(ledger.id));
    final memberSpendingAsync = ref.watch(ledgerMemberSpendingProvider(ledger.id));
    final currentMonthStr = AppDateFormat.formatMonthYear(DateTime.now());

    return RefreshIndicator(
      onRefresh: () => _handleForcePull(ledger),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
        // Month total card
        GlassCard(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tổng chi tháng $currentMonthStr',
                style: AppTextStyles.captionMedium.copyWith(
                  color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                ),
              ),
              const SizedBox(height: 8),
              monthTotalAsync.when(
                data: (total) => Text(
                  MoneyFormat.format(total),
                  style: AppTextStyles.display.copyWith(
                    color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                loading: () => const Text('Đang tính...'),
                error: (_, _) => const Text('0 ₫'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Prominent button "Xem sổ này" (G12.5 §1)
        PrimaryButton(
          label: 'Xem sổ này',
          icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 20),
          onPressed: () => _handleSelectAsActive(ledger),
        ),
        const SizedBox(height: 12),

        // Pull status & manual refresh button (T4)
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                ledger.lastPulledAt != null
                    ? 'Cập nhật từ máy chủ lúc ${AppDateFormat.formatTime(ledger.lastPulledAt!.millisecondsSinceEpoch)}'
                    : 'Chưa cập nhật từ máy chủ',
                style: AppTextStyles.caption.copyWith(
                  color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                ),
              ),
              if (_lastPullResultText != null) ...[
                const SizedBox(height: 4),
                Text(
                  _lastPullResultText!,
                  style: AppTextStyles.caption.copyWith(
                    color: isDark ? AppColors.darkSuccess : AppColors.lightSuccess,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              SecondaryButton(
                label: _isRefreshingPull ? 'Đang làm mới...' : 'Làm mới sổ này',
                icon: const Icon(Icons.cloud_download_outlined, size: 18),
                onPressed: _isRefreshingPull ? null : () => _handleForcePull(ledger),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Section "Ai chi bao nhiêu" (G12.5 §1)
        Text(
          'Ai chi bao nhiêu',
          style: AppTextStyles.heading.copyWith(
            fontWeight: FontWeight.bold,
            color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
          ),
        ),
        const SizedBox(height: 12),

        memberSpendingAsync.when(
          data: (members) {
            if (members.isEmpty) {
              return GlassCard(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    'Chưa có khoản chi nào trong tháng này',
                    style: TextStyle(
                      color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                    ),
                  ),
                ),
              );
            }

            return Column(
              children: members.map((m) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: GlassCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 16,
                                    backgroundColor: (isDark ? AppColors.darkAccent : AppColors.lightAccent).withValues(alpha: 0.2),
                                    child: Text(
                                      m.name.isNotEmpty ? m.name[0].toUpperCase() : 'U',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      m.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.bodyMedium.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              MoneyFormat.format(m.totalVnd),
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.bold,
                                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: (m.percentage / 100.0).clamp(0.0, 1.0),
                                  minHeight: 6,
                                  backgroundColor: isDark ? Colors.white10 : Colors.black12,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    isDark ? AppColors.darkAccent : AppColors.lightAccent,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              '${m.percentage.toStringAsFixed(1)}%',
                              style: AppTextStyles.caption.copyWith(
                                fontWeight: FontWeight.w600,
                                color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator.adaptive()),
          error: (e, _) => Text('Lỗi tải số liệu: $e'),
        ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 2: THÀNH VIÊN (G12.5 §2)
  // ==========================================
  Widget _buildMembersTab(
    BuildContext context,
    Ledger? ledger,
    AppUser? user,
    bool isOwner,
    bool isDark,
  ) {
    if (ledger == null) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }

    final members = ledger.members.entries.toList();

    return RefreshIndicator(
      onRefresh: () => _handleForcePull(ledger),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Danh sách thành viên (${members.length}/5)',
              style: AppTextStyles.heading.copyWith(
                fontWeight: FontWeight.bold,
                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        ...members.map((entry) {
          final memberUid = entry.key;
          final member = entry.value;
          final isThisMemberOwner = member.role == 'owner';
          final isCurrentUser = user != null && user.uid == memberUid;

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            child: GlassCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: (isDark ? AppColors.darkAccent : AppColors.lightAccent).withValues(alpha: 0.2),
                    child: Text(
                      member.name.isNotEmpty ? member.name[0].toUpperCase() : 'U',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                member.name,
                                style: AppTextStyles.bodyMedium.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isCurrentUser) ...[
                              const SizedBox(width: 6),
                              Text(
                                '(Tôi)',
                                style: AppTextStyles.caption.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: (isThisMemberOwner
                                        ? (isDark ? AppColors.darkWarning : AppColors.lightWarning)
                                        : (isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary))
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isThisMemberOwner ? 'Trưởng sổ' : 'Thành viên',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isThisMemberOwner
                                      ? (isDark ? AppColors.darkWarning : AppColors.lightWarning)
                                      : (isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Gia nhập: ${AppDateFormat.formatDate(member.joinedAt.millisecondsSinceEpoch)}',
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 11,
                                color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Owner-only buttons: "Mời ra khỏi sổ" & "Chuyển quyền trưởng" (G12.5 §2)
                  // Role-based visibility: HIDDEN for members!
                  if (isOwner && !isThisMemberOwner) ...[
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert_rounded),
                      tooltip: 'Tùy chọn',
                      onSelected: (val) async {
                        if (val == 'transfer') {
                          final confirmed = await ConfirmDialog.show(
                            context,
                            title: 'Chuyển quyền trưởng sổ?',
                            message: 'Bạn sẽ chuyển quyền trưởng sổ cho "${member.name}". Bạn sẽ trở thành thành viên thông thường.',
                            confirmText: 'Chuyển quyền',
                            cancelText: 'Hủy',
                          );
                          if (confirmed == true && mounted) {
                            try {
                              await ref.read(ledgerServiceProvider).transferOwnership(
                                    ledgerId: ledger.id,
                                    currentOwnerUid: user!.uid,
                                    currentOwnerName: user.displayName ?? 'Trưởng sổ',
                                    newOwnerUid: memberUid,
                                    newOwnerName: member.name,
                                  );
                              ref.invalidate(userLedgersProvider);
                              if (context.mounted) {
                                AppToast.showSuccess(context, 'Đã chuyển quyền trưởng sổ');
                              }
                            } catch (e) {
                              if (context.mounted) {
                                AppToast.showError(context, 'Lỗi: $e');
                              }
                            }
                          }
                        } else if (val == 'remove') {
                          final confirmed = await ConfirmDialog.show(
                            context,
                            title: 'Mời ra khỏi sổ?',
                            message: 'Mời thành viên "${member.name}" ra khỏi sổ chi tiêu? Thành viên này sẽ mất quyền xem và ghi chép.',
                            confirmText: 'Mời ra khỏi sổ',
                            cancelText: 'Hủy',
                            isDestructive: true,
                          );
                          if (confirmed == true && mounted) {
                            try {
                              await ref.read(ledgerServiceProvider).removeMember(
                                    ledgerId: ledger.id,
                                    ownerUid: user!.uid,
                                    targetUid: memberUid,
                                    targetName: member.name,
                                  );
                              ref.invalidate(userLedgersProvider);
                              if (context.mounted) {
                                AppToast.showSuccess(context, 'Đã mời "${member.name}" ra khỏi sổ');
                              }
                            } catch (e) {
                              if (context.mounted) {
                                AppToast.showError(context, 'Lỗi: $e');
                              }
                            }
                          }
                        }
                      },
                      itemBuilder: (ctx) => [
                        const PopupMenuItem(
                          value: 'transfer',
                          child: Text('Chuyển quyền trưởng'),
                        ),
                        const PopupMenuItem(
                          value: 'remove',
                          child: Text('Mời ra khỏi sổ', style: TextStyle(color: Colors.redAccent)),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        }),

        const SizedBox(height: 24),

        // Member-only "Rời sổ" button (G12.5 §2)
        // HIDDEN for owner (the owner must transfer first)!
        if (!isOwner && ledger.isShared && user != null) ...[
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.redAccent,
              side: const BorderSide(color: Colors.redAccent),
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: () async {
              final confirmed = await ConfirmDialog.show(
                context,
                title: 'Rời sổ chi tiêu?',
                message: 'Bạn có chắc chắn muốn rời khỏi sổ "${ledger.name}"?',
                confirmText: 'Rời sổ',
                cancelText: 'Ở lại',
                isDestructive: true,
              );
              if (confirmed == true && mounted) {
                try {
                  await ref.read(ledgerServiceProvider).leaveLedger(
                        ledgerId: ledger.id,
                        uid: user.uid,
                        userName: user.displayName ?? 'Thành viên',
                      );
                  final activeId = ref.read(activeLedgerIdProvider);
                  if (activeId == ledger.id) {
                    await ref.read(activeLedgerIdProvider.notifier).resetToPersonal();
                  }
                  ref.invalidate(userLedgersProvider);
                  if (context.mounted) {
                    AppToast.showSuccess(context, 'Đã rời khỏi sổ "${ledger.name}"');
                    Navigator.of(context).pop();
                  }
                } catch (e) {
                  if (context.mounted) {
                    AppToast.showError(context, 'Lỗi khi rời sổ: $e');
                  }
                }
              }
            },
            icon: const Icon(Icons.exit_to_app_rounded),
            label: const Text('Rời sổ', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
        ],
      ),
    );
  }

  // ==========================================
  // TAB 3: YÊU CẦU XÓA (G12.5 §3)
  // ==========================================
  Widget _buildDeleteRequestsTab(
    BuildContext context,
    Ledger? ledger,
    AppUser? user,
    bool isOwner,
    bool isDark,
  ) {
    if (ledger == null) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }

    final requestsAsync = ref.watch(ledgerPendingRequestsProvider(ledger.id));

    return requestsAsync.when(
      data: (allRequests) {
        // Members see only their own requests; Owner sees all (G12.5 §3)
        final requests = isOwner
            ? allRequests
            : allRequests.where((r) => r.deleteRequest?.byUid == user?.uid).toList();

        if (requests.isEmpty) {
          return RefreshIndicator(
            onRefresh: () => _handleForcePull(ledger),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 48, 20, 32),
              children: [
                EmptyState(
                  icon: Icons.check_circle_outline_rounded,
                  title: 'Không có yêu cầu xóa',
                  subtitle: isOwner
                      ? 'Tất cả các khoản chi trong sổ này đều ổn định.'
                      : 'Bạn không có yêu cầu xóa khoản chi nào đang chờ duyệt.',
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () => _handleForcePull(ledger),
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            itemCount: requests.length,
            itemBuilder: (ctx, index) {
            final exp = requests[index];
            final reqTime = exp.deleteRequest?.at != null
                ? AppDateFormat.formatDateTime(exp.deleteRequest!.at.millisecondsSinceEpoch)
                : 'Mới đây';
            final reqName = exp.deleteRequest?.byName.isNotEmpty == true
                ? exp.deleteRequest!.byName
                : 'Thành viên';

            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              child: GlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Photo thumbnail (G12.5 §3)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            width: 60,
                            height: 60,
                            child: _buildExpensePhoto(exp),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                exp.title,
                                style: AppTextStyles.bodyMedium.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                MoneyFormat.format(exp.amountVnd),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Yêu cầu bởi: $reqName · $reqTime',
                                style: AppTextStyles.caption.copyWith(
                                  color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 10),

                    // Action buttons (Role-based visibility: G12.5 §3)
                    if (isOwner) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(80, 44),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () => _handleOwnerRejectDelete(exp, user, ledger),
                            child: const Text('Giữ lại'),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.redAccent,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(80, 44),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () => _handleOwnerApproveDelete(exp, user, ledger),
                            child: const Text('Xóa hẳn'),
                          ),
                        ],
                      ),
                    ] else ...[
                      // Member button: "Hủy yêu cầu"
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(100, 44),
                          ),
                          onPressed: () => _handleCancelDeleteRequest(exp, user, ledger),
                          icon: const Icon(Icons.undo_rounded, size: 16),
                          label: const Text('Hủy yêu cầu'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator.adaptive()),
      error: (e, _) => Center(child: Text('Lỗi: $e')),
    );
  }

  Widget _buildExpensePhoto(Expense exp) {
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

  Future<void> _handleOwnerApproveDelete(Expense exp, AppUser? user, Ledger ledger) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Xóa hẳn khoản chi?',
      message: 'Khoản chi "${exp.title}" sẽ bị xóa vĩnh viễn khỏi sổ "${ledger.name}".',
      confirmText: 'Xóa hẳn',
      isDestructive: true,
    );

    if (confirmed == true && mounted) {
      final repo = ref.read(expenseRepositoryProvider);
      try {
        if (!ledger.isPersonal) {
          final log = ActivityLog.create(
            ledgerId: ledger.id,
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
        if (mounted) {
          AppToast.showSuccess(context, 'Đã duyệt xóa khoản chi');
        }
      } catch (e) {
        if (mounted) AppToast.showError(context, 'Lỗi: $e');
      }
    }
  }

  Future<void> _handleOwnerRejectDelete(Expense exp, AppUser? user, Ledger ledger) async {
    final repo = ref.read(expenseRepositoryProvider);
    try {
      await repo.clearDeleteRequest(exp.id);
      if (!ledger.isPersonal) {
        final log = ActivityLog.create(
          ledgerId: ledger.id,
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
      if (mounted) {
        AppToast.showSuccess(context, 'Đã giữ lại khoản chi');
      }
    } catch (e) {
      if (mounted) AppToast.showError(context, 'Lỗi: $e');
    }
  }

  Future<void> _handleCancelDeleteRequest(Expense exp, AppUser? user, Ledger ledger) async {
    final repo = ref.read(expenseRepositoryProvider);
    try {
      await repo.clearDeleteRequest(exp.id);
      if (!ledger.isPersonal) {
        final log = ActivityLog.create(
          ledgerId: ledger.id,
          actorUid: user?.uid ?? '',
          actorName: user?.displayName ?? 'Thành viên',
          action: 'delete_request_cancel',
          expenseId: exp.id,
          title: exp.title,
          amountVnd: exp.amountVnd,
        );
        final db = await LocalDb.database;
        await db.insert(LocalDb.tableActivityLogs, log.toMap());
      }
      if (mounted) {
        AppToast.showSuccess(context, 'Đã hủy yêu cầu xóa');
      }
    } catch (e) {
      if (mounted) AppToast.showError(context, 'Lỗi: $e');
    }
  }

  // ==========================================
  // TAB 4: LỊCH SỬ HOẠT ĐỘNG (G12.5 §4)
  // ==========================================
  Widget _buildActivityLogTab(BuildContext context, Ledger? ledger, bool isDark) {
    if (ledger == null) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }

    final logsAsync = ref.watch(ledgerActivityLogsProvider(ledger.id));
    return logsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator.adaptive()),
      error: (e, _) => Center(
        child: Text(
          'Không thể tải lịch sử: $e',
          style: TextStyle(color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary),
        ),
      ),
      data: (allLogs) {
        var logs = allLogs;

        // Filter by member if selected
        if (_selectedMemberUid != null) {
          logs = logs.where((l) => l.actorUid == _selectedMemberUid).toList();
        }

        // Filter by action if selected
        if (_selectedAction != null && _selectedAction != 'all') {
          logs = logs.where((l) => l.action == _selectedAction).toList();
        }

        return Column(
          children: [
            // Filter Bar (G12.5 §4)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    // Member Filter dropdown
                    DropdownButton<String?>(
                      value: _selectedMemberUid,
                      hint: const Text('Tất cả thành viên', style: TextStyle(fontSize: 12)),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Tất cả thành viên')),
                        ...ledger.members.entries.map(
                          (e) => DropdownMenuItem(value: e.key, child: Text(e.value.name)),
                        ),
                      ],
                      onChanged: (val) => setState(() => _selectedMemberUid = val),
                    ),
                    const SizedBox(width: 12),
                    // Action Filter dropdown
                    DropdownButton<String?>(
                      value: _selectedAction,
                      hint: const Text('Tất cả hành động', style: TextStyle(fontSize: 12)),
                      items: const [
                        DropdownMenuItem(value: 'all', child: Text('Tất cả hành động')),
                        DropdownMenuItem(value: 'expense_add', child: Text('Thêm khoản chi')),
                        DropdownMenuItem(value: 'expense_edit', child: Text('Sửa khoản chi')),
                        DropdownMenuItem(value: 'delete_request', child: Text('Yêu cầu xóa')),
                        DropdownMenuItem(value: 'delete_approve', child: Text('Duyệt xóa')),
                        DropdownMenuItem(value: 'delete_reject', child: Text('Giữ lại')),
                        DropdownMenuItem(value: 'member_join', child: Text('Gia nhập')),
                        DropdownMenuItem(value: 'member_leave', child: Text('Rời sổ')),
                        DropdownMenuItem(value: 'member_remove', child: Text('Xóa thành viên')),
                        DropdownMenuItem(value: 'owner_transfer', child: Text('Chuyển quyền')),
                      ],
                      onChanged: (val) => setState(() => _selectedAction = val),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),

            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _handleForcePull(ledger),
                child: logs.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 48, 16, 32),
                        children: const [
                          EmptyState(
                            icon: Icons.history_rounded,
                            title: 'Chưa có nhật ký hoạt động',
                            subtitle: 'Mọi thao tác thêm, sửa, xóa, thành viên sẽ được ghi nhận tại đây.',
                          ),
                        ],
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                        itemCount: logs.length,
                        itemBuilder: (ctx, index) {
                          final log = logs[index];
                          return _buildLogItem(log, isDark);
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLogItem(ActivityLog log, bool isDark) {
    final actionText = _formatActionLabel(log.action);
    final timeStr = AppDateFormat.formatDateTime(log.createdAt.millisecondsSinceEpoch);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: (isDark ? AppColors.darkAccent : AppColors.lightAccent).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _iconForAction(log.action),
                size: 16,
                color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RichText(
                    text: TextSpan(
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontSize: 13,
                        color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                      ),
                      children: [
                        TextSpan(
                          text: log.actorName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        TextSpan(text: ' $actionText'),
                        if (log.title != null && log.title!.isNotEmpty) ...[
                          const TextSpan(text: ' "'),
                          TextSpan(
                            text: log.title!,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const TextSpan(text: '"'),
                        ],
                      ],
                    ),
                  ),
                  if (log.amountVnd != null && log.amountVnd! > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      MoneyFormat.format(log.amountVnd!),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                      ),
                    ),
                  ],
                  const SizedBox(height: 2),
                  Text(
                    timeStr,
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
      ),
    );
  }

  String _formatActionLabel(String action) {
    switch (action) {
      case 'expense_add':
        return 'đã thêm khoản chi';
      case 'expense_edit':
        return 'đã sửa khoản chi';
      case 'delete_request':
        return 'đã yêu cầu xóa';
      case 'delete_request_cancel':
        return 'đã hủy yêu cầu xóa';
      case 'delete_approve':
        return 'đã duyệt xóa';
      case 'delete_reject':
        return 'đã từ chối xóa (giữ lại)';
      case 'member_join':
        return 'đã gia nhập sổ';
      case 'member_leave':
        return 'đã rời sổ';
      case 'member_remove':
        return 'đã bị mời ra khỏi sổ';
      case 'owner_transfer':
        return 'đã chuyển quyền trưởng sổ';
      case 'invite_created':
        return 'đã tạo mã mời';
      default:
        return 'đã thao tác';
    }
  }

  IconData _iconForAction(String action) {
    switch (action) {
      case 'expense_add':
        return Icons.add_circle_outline_rounded;
      case 'expense_edit':
        return Icons.edit_outlined;
      case 'delete_request':
      case 'delete_approve':
      case 'delete_reject':
        return Icons.delete_outline_rounded;
      case 'member_join':
        return Icons.person_add_outlined;
      case 'member_leave':
      case 'member_remove':
        return Icons.person_remove_outlined;
      case 'owner_transfer':
        return Icons.swap_horiz_rounded;
      default:
        return Icons.info_outline_rounded;
    }
  }

  // ==========================================
  // TAB 5: MỜI THÀNH VIÊN (Owner Only: G12.5 §5)
  // ==========================================
  Widget _buildInviteTab(BuildContext context, Ledger? ledger, bool isDark) {
    if (ledger == null || !ledger.isShared) {
      return const SizedBox();
    }

    if (ledger.memberCount >= 5) {
      return Center(
        child: EmptyState(
          icon: Icons.group_rounded,
          title: 'Sổ đã đủ thành viên',
          subtitle: 'Sổ chi tiêu nhóm đã đạt tối đa 5 thành viên.',
        ),
      );
    }

    if (_isInviteLoading) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }

    if (_inviteInfo == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('Chưa có mã mời hoạt động'),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _generateInviteCode,
              child: const Text('Tạo mã mời'),
            ),
          ],
        ),
      );
    }

    final remainingSec = _inviteInfo!.remainingTime.inSeconds;
    final minutes = remainingSec ~/ 60;
    final seconds = remainingSec % 60;
    final timeString = '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    final progress = (remainingSec / 900.0).clamp(0.0, 1.0);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        children: [
          GlassCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  'Mã mời tham gia sổ',
                  style: AppTextStyles.heading.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  'Mã có hiệu lực trong 15 phút và tự làm mới khi hết hạn.',
                  style: AppTextStyles.caption.copyWith(
                    color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),

                // Countdown ring (G5, G12.5 §5)
                Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 140,
                      height: 140,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 6,
                        backgroundColor: isDark ? Colors.white10 : Colors.black12,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          remainingSec < 120
                              ? Colors.redAccent
                              : (isDark ? AppColors.darkAccent : AppColors.lightAccent),
                        ),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          timeString,
                          style: AppTextStyles.heading.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                        Text(
                          'còn lại',
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 11,
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Formatted XXXX-XXXX Code
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  decoration: BoxDecoration(
                    color: (isDark ? AppColors.darkAccent : AppColors.lightAccent).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: (isDark ? AppColors.darkAccent : AppColors.lightAccent).withValues(alpha: 0.3),
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    _inviteInfo!.code,
                    style: AppTextStyles.display.copyWith(
                      letterSpacing: 3,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Buttons "Sao chép" & "Hủy mã" (G12.5 §5)
                Row(
                  children: [
                    Expanded(
                      child: PrimaryButton(
                        label: 'Sao chép',
                        icon: const Icon(Icons.copy_rounded, size: 18, color: Colors.white),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _inviteInfo!.code));
                          AppToast.showSuccess(context, 'Đã sao chép mã mời: ${_inviteInfo!.code}');
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: () async {
                          final inviteService = ref.read(inviteServiceProvider);
                          await inviteService.cancelInviteCode(_inviteInfo!.code);
                          if (!context.mounted) return;
                          AppToast.show(context, message: 'Đã hủy mã mời');
                          _generateInviteCode();
                        },
                        child: const Text('Hủy mã'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

