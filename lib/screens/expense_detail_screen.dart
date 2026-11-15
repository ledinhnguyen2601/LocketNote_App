import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/local_db.dart';
import '../models/activity_log.dart';
import '../models/expense.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/date_format.dart';
import '../utils/money_format.dart';
import '../utils/validators.dart';
import '../widgets/app_toast.dart';
import '../widgets/buttons.dart';
import '../widgets/category_chip.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/glass_card.dart';
import '../widgets/glass_text_field.dart';
import '../widgets/gradient_background.dart';
import '../widgets/money_field.dart';
import '../widgets/sync_badge.dart';
import 'photo_viewer_screen.dart';

class ExpenseDetailScreen extends ConsumerStatefulWidget {
  final String expenseId;

  const ExpenseDetailScreen({
    super.key,
    required this.expenseId,
  });

  @override
  ConsumerState<ExpenseDetailScreen> createState() => _ExpenseDetailScreenState();
}

class _ExpenseDetailScreenState extends ConsumerState<ExpenseDetailScreen> {
  final ExpenseRepository _repo = ExpenseRepository();
  Expense? _expense;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadExpense();
  }

  Future<void> _loadExpense() async {
    setState(() => _isLoading = true);
    final item = await _repo.getById(widget.expenseId);
    if (mounted) {
      setState(() {
        _expense = item;
        _isLoading = false;
      });
    }
  }

  void _openPhotoViewer() {
    if (_expense == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PhotoViewerScreen(
          localImagePath: _expense!.localImagePath,
          imageUrl: _expense!.imageUrl,
          title: _expense!.title,
        ),
      ),
    );
  }

  Future<void> _handleDelete() async {
    if (_expense == null) return;
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Xóa khoản chi',
      message: 'Khoản chi này sẽ bị xóa khỏi nhật ký và dữ liệu đám mây.',
      confirmText: 'Xóa',
      isDestructive: true,
    );

    if (confirmed == true && mounted) {
      await _repo.softDelete(_expense!.id);
      if (mounted) {
        AppToast.showSuccess(context, 'Đã xóa khoản chi');
        context.pop();
      }
    }
  }

  Future<void> _handleRequestDelete() async {
    if (_expense == null) return;
    final user = ref.read(authStateProvider).value;
    if (user == null) return;

    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Yêu cầu xóa khoản chi',
      message: 'Gửi yêu cầu xóa khoản chi này đến trưởng sổ để duyệt?',
      confirmText: 'Gửi yêu cầu',
      isDestructive: true,
    );

    if (confirmed == true && mounted) {
      final req = DeleteRequest(
        byUid: user.uid,
        byName: user.displayName ?? 'Thành viên',
        at: DateTime.now().toUtc(),
      );
      await _repo.setDeleteRequest(_expense!.id, req);

      if (_expense!.ledgerId != null && !_expense!.ledgerId!.startsWith('personal_')) {
        try {
          final log = ActivityLog.create(
            ledgerId: _expense!.ledgerId!,
            actorUid: user.uid,
            actorName: user.displayName ?? 'Thành viên',
            action: 'delete_request',
            expenseId: _expense!.id,
            title: _expense!.title,
            amountVnd: _expense!.amountVnd,
          );
          final db = await LocalDb.database;
          await db.insert(LocalDb.tableActivityLogs, log.toMap());
        } catch (_) {}
      }

      if (mounted) {
        AppToast.showSuccess(context, 'Đã gửi yêu cầu xóa tới trưởng sổ');
        _loadExpense();
      }
    }
  }

  Future<void> _handleCancelDeleteRequest() async {
    if (_expense == null) return;
    final user = ref.read(authStateProvider).value;
    if (user == null) return;

    await _repo.clearDeleteRequest(_expense!.id);

    if (_expense!.ledgerId != null && !_expense!.ledgerId!.startsWith('personal_')) {
      try {
        final log = ActivityLog.create(
          ledgerId: _expense!.ledgerId!,
          actorUid: user.uid,
          actorName: user.displayName ?? 'Thành viên',
          action: 'delete_request_cancel',
          expenseId: _expense!.id,
          title: _expense!.title,
          amountVnd: _expense!.amountVnd,
        );
        final db = await LocalDb.database;
        await db.insert(LocalDb.tableActivityLogs, log.toMap());
      } catch (_) {}
    }

    if (mounted) {
      AppToast.show(context, message: 'Đã hủy yêu cầu xóa');
      _loadExpense();
    }
  }

  Future<void> _handleOwnerApproveDelete() async {
    if (_expense == null) return;
    final user = ref.read(authStateProvider).value;

    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Xóa hẳn khoản chi',
      message: 'Duyệt yêu cầu xóa và xóa vĩnh viễn khoản chi này khỏi sổ?',
      confirmText: 'Xóa hẳn',
      isDestructive: true,
    );

    if (confirmed == true && mounted) {
      if (_expense!.ledgerId != null && !_expense!.ledgerId!.startsWith('personal_')) {
        try {
          final log = ActivityLog.create(
            ledgerId: _expense!.ledgerId!,
            actorUid: user?.uid ?? '',
            actorName: user?.displayName ?? 'Trưởng sổ',
            action: 'delete_approve',
            expenseId: _expense!.id,
            title: _expense!.title,
            amountVnd: _expense!.amountVnd,
          );
          final db = await LocalDb.database;
          await db.insert(LocalDb.tableActivityLogs, log.toMap());
        } catch (_) {}
      }

      await _repo.softDelete(_expense!.id);
      if (mounted) {
        AppToast.showSuccess(context, 'Đã duyệt xóa khoản chi');
        context.pop();
      }
    }
  }

  Future<void> _handleOwnerRejectDelete() async {
    if (_expense == null) return;
    final user = ref.read(authStateProvider).value;

    await _repo.clearDeleteRequest(_expense!.id);

    if (_expense!.ledgerId != null && !_expense!.ledgerId!.startsWith('personal_')) {
      try {
        final log = ActivityLog.create(
          ledgerId: _expense!.ledgerId!,
          actorUid: user?.uid ?? '',
          actorName: user?.displayName ?? 'Trưởng sổ',
          action: 'delete_reject',
          expenseId: _expense!.id,
          title: _expense!.title,
          amountVnd: _expense!.amountVnd,
        );
        final db = await LocalDb.database;
        await db.insert(LocalDb.tableActivityLogs, log.toMap());
      } catch (_) {}
    }

    if (mounted) {
      AppToast.show(context, message: 'Đã giữ lại khoản chi');
      _loadExpense();
    }
  }

  void _showEditSheet() {
    if (_expense == null) return;

    final titleController = TextEditingController(text: _expense!.title);
    int currentAmount = _expense!.amountVnd;
    final noteController = TextEditingController(text: _expense!.note ?? '');
    final addressController = TextEditingController(text: _expense!.address ?? '');
    String selectedCategory = _expense!.category;
    final DateTime selectedDateTime = DateTime.fromMillisecondsSinceEpoch(_expense!.takenAt, isUtc: true).toLocal();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        bool isDirty() {
          return titleController.text.trim() != _expense!.title ||
              currentAmount != _expense!.amountVnd ||
              selectedCategory != _expense!.category ||
              addressController.text.trim() != (_expense!.address ?? '') ||
              noteController.text.trim() != (_expense!.note ?? '');
        }

        Future<bool> confirmDiscardEdit(BuildContext sheetCtx) async {
          if (!isDirty()) return true;
          final discard = await ConfirmDialog.show(
            sheetCtx,
            title: 'Hủy khoản chi này?',
            message: 'Dữ liệu chưa lưu sẽ mất.',
            confirmText: 'Hủy bỏ',
            cancelText: 'Ở lại',
            isDestructive: true,
          );
          return discard == true;
        }

        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;

            return PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, result) async {
                if (didPop) return;
                if (await confirmDiscardEdit(ctx)) {
                  if (ctx.mounted) Navigator.of(ctx).pop();
                }
              },
              child: Container(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 16,
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
                ),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Sửa khoản chi',
                            style: AppTextStyles.heading.copyWith(
                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                            ),
                          ),
                          IconButton(
                            key: const Key('edit_sheet_close_button'),
                            icon: const Icon(Icons.close_rounded, size: 24),
                            padding: const EdgeInsets.all(12),
                            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                            onPressed: () async {
                              if (await confirmDiscardEdit(ctx)) {
                                if (ctx.mounted) Navigator.of(ctx).pop();
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                    // Title
                    GlassTextField(
                      controller: titleController,
                      labelText: 'Tên món đồ',
                      hintText: 'Nhập tên món đồ...',
                    ),
                    const SizedBox(height: 12),

                    // Amount
                    MoneyField(
                      initialAmount: currentAmount,
                      onAmountChanged: (val) {
                        currentAmount = val;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Category chips
                    Text(
                      'Danh mục',
                      style: AppTextStyles.captionMedium.copyWith(
                        color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        'Ăn uống',
                        'Đi lại',
                        'Mua sắm',
                        'Hóa đơn',
                        'Sức khỏe',
                        'Khác',
                      ].map((cat) {
                        return CategoryChip(
                          label: cat,
                          isSelected: selectedCategory == cat,
                          onSelected: (_) {
                            setSheetState(() => selectedCategory = cat);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),

                    // Address
                    GlassTextField(
                      controller: addressController,
                      labelText: 'Địa điểm',
                      hintText: 'Nhập địa điểm...',
                      prefixIcon: const Icon(Icons.location_on_outlined, size: 20),
                    ),
                    const SizedBox(height: 12),

                    // Note
                    GlassTextField(
                      controller: noteController,
                      labelText: 'Ghi chú',
                      hintText: 'Ghi chú thêm (không bắt buộc)...',
                      maxLines: 2,
                    ),
                    const SizedBox(height: 24),

                    // Save Button
                    PrimaryButton(
                      label: 'Lưu thay đổi',
                      onPressed: () async {
                        final title = titleController.text.trim();
                        final titleError = Validators.validateTitle(title);
                        if (titleError != null) {
                          AppToast.showError(ctx, titleError);
                          return;
                        }

                        final amountError = Validators.validateAmount(currentAmount);
                        if (amountError != null) {
                          AppToast.showError(ctx, amountError);
                          return;
                        }

                        final Map<String, dynamic> beforeDiff = {};
                        final Map<String, dynamic> afterDiff = {};
                        if (_expense!.title != title) {
                          beforeDiff['title'] = _expense!.title;
                          afterDiff['title'] = title;
                        }
                        if (_expense!.amountVnd != currentAmount) {
                          beforeDiff['amountVnd'] = _expense!.amountVnd;
                          afterDiff['amountVnd'] = currentAmount;
                        }
                        if (_expense!.category != selectedCategory) {
                          beforeDiff['category'] = _expense!.category;
                          afterDiff['category'] = selectedCategory;
                        }
                        final newAddress = addressController.text.trim().isEmpty ? null : addressController.text.trim();
                        if (_expense!.address != newAddress) {
                          beforeDiff['address'] = _expense!.address;
                          afterDiff['address'] = newAddress;
                        }
                        final newNote = noteController.text.trim().isEmpty ? null : noteController.text.trim();
                        if (_expense!.note != newNote) {
                          beforeDiff['note'] = _expense!.note;
                          afterDiff['note'] = newNote;
                        }
                        final newTakenAt = selectedDateTime.toUtc().millisecondsSinceEpoch;
                        if (_expense!.takenAt != newTakenAt) {
                          beforeDiff['takenAt'] = _expense!.takenAt;
                          afterDiff['takenAt'] = newTakenAt;
                        }

                        final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
                        if (newTakenAt > nowMs) {
                          AppToast.showError(ctx, 'Không thể chọn thời điểm trong tương lai');
                          return;
                        }

                        final user = ref.read(authStateProvider).value;
                        final updated = _expense!.copyWith(
                          title: title,
                          amountVnd: currentAmount,
                          category: selectedCategory,
                          address: newAddress,
                          note: newNote,
                          takenAt: newTakenAt,
                          updatedBy: user?.uid,
                        );

                        await _repo.update(updated);

                        if (_expense!.ledgerId != null &&
                            !_expense!.ledgerId!.startsWith('personal_') &&
                            beforeDiff.isNotEmpty) {
                          try {
                            final log = ActivityLog.create(
                              ledgerId: _expense!.ledgerId!,
                              actorUid: user?.uid ?? '',
                              actorName: user?.displayName ?? 'Thành viên',
                              action: 'expense_edit',
                              expenseId: _expense!.id,
                              title: updated.title,
                              amountVnd: updated.amountVnd,
                              before: beforeDiff,
                              after: afterDiff,
                            );
                            final db = await LocalDb.database;
                            await db.insert(LocalDb.tableActivityLogs, log.toMap());
                          } catch (_) {}
                        }

                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) {
                          AppToast.showSuccess(context, 'Đã cập nhật khoản chi');
                          _loadExpense();
                        }
                      },
                    ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _getSyncDetailText(Expense exp) {
    switch (exp.syncStatus) {
      case 'synced':
        return 'Đã đồng bộ lên đám mây an toàn.';
      case 'syncing':
        return 'Đang tải ảnh và cập nhật dữ liệu...';
      case 'failed':
        return 'Lỗi đồng bộ: ${exp.lastError ?? 'Không xác định'}. Sẽ tự động thử lại khi có mạng.';
      case 'pending':
      default:
        return 'Chờ kết nối mạng để tải ảnh lên imgBB và lưu đám mây.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_isLoading) {
      return const Scaffold(
        body: GradientBackground(
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_expense == null || _expense!.deleted) {
      return Scaffold(
        body: GradientBackground(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.info_outline_rounded, size: 48, color: Colors.grey),
                const SizedBox(height: 16),
                const Text('Khoản chi này không tồn tại hoặc đã bị xóa.'),
                const SizedBox(height: 16),
                SecondaryButton(
                  label: 'Quay lại',
                  onPressed: () => context.pop(),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final exp = _expense!;
    final dateFormatted = AppDateFormat.formatDateTime(exp.takenAt);

    final user = ref.watch(authStateProvider).value;
    final activeLedger = ref.watch(activeLedgerProvider).value;

    final isPersonal = exp.ledgerId == null ||
        exp.ledgerId!.startsWith('personal_') ||
        (activeLedger?.isPersonal ?? false);
    final isOwner = isPersonal ||
        (user != null && (activeLedger?.isOwner(user.uid) ?? false)) ||
        (exp.ownerUid == user?.uid);
    final isCreator = user != null &&
        (exp.createdBy == user.uid || (exp.createdBy == null && isOwner));
    final canEdit = isPersonal || isOwner || isCreator;

    ImageProvider? imageProvider;
    if (exp.localImagePath != null && File(exp.localImagePath!).existsSync()) {
      imageProvider = FileImage(File(exp.localImagePath!));
    } else if (exp.imageUrl != null && exp.imageUrl!.isNotEmpty) {
      imageProvider = NetworkImage(exp.imageUrl!);
    }

    return Scaffold(
      extendBody: true,
      body: GradientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              // Top Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    key: const Key('detail_back_button'),
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                    padding: const EdgeInsets.all(12),
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () => context.pop(),
                  ),
                  Text(
                    'Chi tiết khoản chi',
                    style: AppTextStyles.heading.copyWith(
                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                    ),
                  ),
                  if (canEdit)
                    IconButton(
                      key: const Key('detail_edit_button'),
                      icon: const Icon(Icons.edit_outlined, size: 22),
                      padding: const EdgeInsets.all(12),
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      onPressed: _showEditSheet,
                    )
                  else
                    const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 16),

              // Delete Request Notice Banner (G3)
              if (exp.hasDeleteRequest) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                        size: 24,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Chờ trưởng duyệt xóa',
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.bold,
                                color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Yêu cầu bởi: ${exp.deleteRequest!.byName.isNotEmpty ? exp.deleteRequest!.byName : "Thành viên"}',
                              style: AppTextStyles.caption.copyWith(
                                color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Watermarked Photo Preview Card
              GestureDetector(
                onTap: _openPhotoViewer,
                child: GlassCard(
                  borderRadius: 24,
                  padding: EdgeInsets.zero,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      children: [
                        SizedBox(
                          height: 260,
                          width: double.infinity,
                          child: imageProvider != null
                              ? Image(
                                  image: imageProvider,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const Center(
                                    child: Icon(Icons.broken_image_rounded, size: 48, color: Colors.grey),
                                  ),
                                )
                              : const Center(
                                  child: Icon(Icons.image_not_supported_rounded, size: 48, color: Colors.grey),
                                ),
                        ),
                        // Zoom hint badge
                        Positioned(
                          right: 12,
                          bottom: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.zoom_in_rounded, color: Colors.white, size: 16),
                                SizedBox(width: 4),
                                Text(
                                  'Xem ảnh',
                                  style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Title & Amount Card
              GlassCard(
                borderRadius: 24,
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            exp.title,
                            style: AppTextStyles.title.copyWith(
                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                            ),
                          ),
                        ),
                        CategoryChip(
                          label: exp.category,
                          isSelected: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      MoneyFormat.format(exp.amountVnd),
                      style: AppTextStyles.display.copyWith(
                        color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Info Details (Date, Location, Note)
              GlassCard(
                borderRadius: 24,
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    // Date & Time
                    Row(
                      children: [
                        const Icon(Icons.access_time_rounded, size: 20, color: Colors.grey),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            dateFormatted,
                            style: AppTextStyles.body.copyWith(
                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),

                    // Location
                    Row(
                      children: [
                        const Icon(Icons.location_on_rounded, size: 20, color: Colors.grey),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            exp.address ?? 'Không có địa điểm',
                            style: AppTextStyles.body.copyWith(
                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                            ),
                          ),
                        ),
                        if (exp.address != null)
                          IconButton(
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: exp.address!));
                              AppToast.show(context, message: 'Đã sao chép địa chỉ');
                            },
                          ),
                      ],
                    ),

                    if (exp.note != null && exp.note!.isNotEmpty) ...[
                      const Divider(height: 24),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.notes_rounded, size: 20, color: Colors.grey),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              exp.note!,
                              style: AppTextStyles.body.copyWith(
                                color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (exp.createdByName != null && exp.createdByName!.isNotEmpty) ...[
                      const Divider(height: 24),
                      Row(
                        children: [
                          const Icon(Icons.person_outline_rounded, size: 20, color: Colors.grey),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Người chi: ${exp.createdByName}',
                              style: AppTextStyles.body.copyWith(
                                color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Sync Status Card
              GlassCard(
                borderRadius: 24,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SyncBadge(state: SyncBadgeState.fromString(exp.syncStatus)),
                        const SizedBox(width: 10),
                        Text(
                          'Trạng thái đồng bộ',
                          style: AppTextStyles.captionMedium.copyWith(
                            fontWeight: FontWeight.w600,
                            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _getSyncDetailText(exp),
                      style: AppTextStyles.caption.copyWith(
                        color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Action buttons based on Phase C roles & deleteRequest (G2, G3)
              if (isOwner) ...[
                if (exp.hasDeleteRequest) ...[
                  Row(
                    children: [
                      Expanded(
                        child: PrimaryButton(
                          label: 'Xóa hẳn',
                          icon: const Icon(Icons.delete_forever_rounded),
                          onPressed: _handleOwnerApproveDelete,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SecondaryButton(
                          label: 'Giữ lại',
                          icon: const Icon(Icons.check_circle_outline_rounded),
                          onPressed: _handleOwnerRejectDelete,
                        ),
                      ),
                    ],
                  ),
                  if (canEdit) ...[
                    const SizedBox(height: 12),
                    SecondaryButton(
                      label: 'Sửa khoản chi',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: _showEditSheet,
                    ),
                  ],
                ] else ...[
                  Row(
                    children: [
                      if (canEdit) ...[
                        Expanded(
                          child: SecondaryButton(
                            label: 'Sửa',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: _showEditSheet,
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: GhostButton(
                          label: 'Xóa',
                          icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                          onPressed: _handleDelete,
                        ),
                      ),
                    ],
                  ),
                ],
              ] else ...[
                // Non-owner member in shared ledger
                if (exp.hasDeleteRequest) ...[
                  if (exp.deleteRequest?.byUid == user?.uid)
                    SecondaryButton(
                      label: 'Hủy yêu cầu xóa',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: _handleCancelDeleteRequest,
                    )
                  else
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                              .withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Đang chờ trưởng duyệt yêu cầu xóa',
                          style: AppTextStyles.caption.copyWith(
                            color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ] else ...[
                  Row(
                    children: [
                      if (canEdit) ...[
                        Expanded(
                          child: SecondaryButton(
                            label: 'Sửa',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: _showEditSheet,
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: GhostButton(
                          label: 'Yêu cầu xóa',
                          icon: const Icon(Icons.delete_outline_rounded, color: Colors.orange),
                          onPressed: _handleRequestDelete,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
