import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sqflite/sqflite.dart';
import '../data/local_db.dart';
import '../models/activity_log.dart';
import '../models/ledger.dart';
import '../services/firestore_service.dart';
import '../services/ledger_service.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../utils/date_format.dart';
import '../utils/money_format.dart';
import '../widgets/empty_state.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

class LedgerActivityLogScreen extends ConsumerStatefulWidget {
  final String ledgerId;

  const LedgerActivityLogScreen({super.key, required this.ledgerId});

  @override
  ConsumerState<LedgerActivityLogScreen> createState() => _LedgerActivityLogScreenState();
}

class _LedgerActivityLogScreenState extends ConsumerState<LedgerActivityLogScreen> {
  Ledger? _ledger;
  List<ActivityLog> _logs = [];
  bool _isLoading = true;

  String? _selectedMemberUid; // null = all
  String? _selectedAction; // null = all

  static const Map<String, String> _actionLabels = {
    'all': 'Tất cả hành động',
    'expense_add': 'Thêm khoản chi',
    'expense_edit': 'Sửa khoản chi',
    'delete_request': 'Yêu cầu xóa',
    'delete_request_cancel': 'Hủy yêu cầu xóa',
    'delete_approve': 'Duyệt xóa',
    'delete_reject': 'Giữ lại (từ chối xóa)',
    'member_join': 'Gia nhập sổ',
    'member_leave': 'Rời sổ',
    'member_remove': 'Xóa thành viên',
    'owner_transfer': 'Chuyển quyền trưởng sổ',
    'invite_created': 'Tạo mã mời',
  };

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final ledgerService = ref.read(ledgerServiceProvider);
      final ledger = await ledgerService.getLedgerById(widget.ledgerId);

      // 1. Load local logs
      final db = await LocalDb.database;
      final rows = await db.query(
        LocalDb.tableActivityLogs,
        where: 'ledgerId = ?',
        whereArgs: [widget.ledgerId],
        orderBy: 'createdAt DESC',
      );
      final localLogs = rows.map((r) => ActivityLog.fromMap(r)).toList();

      if (mounted) {
        setState(() {
          _ledger = ledger;
          _logs = localLogs;
          _isLoading = false;
        });
      }

      // 2. Background cloud pull if available
      try {
        final firestore = FirestoreService();
        final cloudLogs = await firestore.fetchActivityLogs(widget.ledgerId, limit: 100);
        if (cloudLogs.isNotEmpty) {
          for (final cl in cloudLogs) {
            await db.insert(
              LocalDb.tableActivityLogs,
              cl.toMap(),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
          final refreshedRows = await db.query(
            LocalDb.tableActivityLogs,
            where: 'ledgerId = ?',
            whereArgs: [widget.ledgerId],
            orderBy: 'createdAt DESC',
          );
          if (mounted) {
            setState(() {
              _logs = refreshedRows.map((r) => ActivityLog.fromMap(r)).toList();
            });
          }
        }
      } catch (_) {}
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<ActivityLog> get _filteredLogs {
    return _logs.where((log) {
      if (_selectedMemberUid != null && _selectedMemberUid!.isNotEmpty) {
        if (log.actorUid != _selectedMemberUid) return false;
      }
      if (_selectedAction != null && _selectedAction != 'all') {
        if (log.action != _selectedAction) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ledgerName = _ledger?.name.isNotEmpty == true ? _ledger!.name : 'Sổ nhóm';
    final members = _ledger?.members ?? {};
    final filtered = _filteredLogs;

    return Scaffold(
      extendBody: true,
      body: GradientBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Top Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                      padding: const EdgeInsets.all(12),
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      onPressed: () => context.pop(),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Lịch sử hoạt động',
                            style: AppTextStyles.heading.copyWith(
                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                            ),
                          ),
                          Text(
                            ledgerName,
                            style: AppTextStyles.caption.copyWith(
                              color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded, size: 22),
                      tooltip: 'Tải lại',
                      onPressed: _loadData,
                    ),
                  ],
                ),
              ),

              // Filter Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    // Member Filter
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: (isDark ? Colors.white : Colors.black).withValues(alpha: isDark ? 0.08 : 0.05),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.1),
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String?>(
                            value: _selectedMemberUid,
                            isExpanded: true,
                            hint: Text(
                              'Tất cả thành viên',
                              style: AppTextStyles.caption.copyWith(
                                color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                              ),
                            ),
                            dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                            items: [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: Text(
                                  'Tất cả thành viên',
                                  style: AppTextStyles.caption.copyWith(
                                    color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                  ),
                                ),
                              ),
                              ...members.entries.map((entry) {
                                return DropdownMenuItem<String?>(
                                  value: entry.key,
                                  child: Text(
                                    entry.value.name,
                                    style: AppTextStyles.caption.copyWith(
                                      color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }),
                            ],
                            onChanged: (val) {
                              setState(() => _selectedMemberUid = val);
                            },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Action Filter
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: (isDark ? Colors.white : Colors.black).withValues(alpha: isDark ? 0.08 : 0.05),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.1),
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String?>(
                            value: _selectedAction ?? 'all',
                            isExpanded: true,
                            dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                            items: _actionLabels.entries.map((entry) {
                              return DropdownMenuItem<String?>(
                                value: entry.key,
                                child: Text(
                                  entry.value,
                                  style: AppTextStyles.caption.copyWith(
                                    color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: (val) {
                              setState(() => _selectedAction = (val == 'all' ? null : val));
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Activity Log List
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : filtered.isEmpty
                        ? EmptyState(
                            title: 'Chưa có hoạt động nào',
                            subtitle: 'Các thao tác thêm, sửa, xóa, duyệt trong sổ nhóm sẽ được ghi lại ở đây.',
                          )
                        : RefreshIndicator(
                            onRefresh: _loadData,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final log = filtered[index];
                                return _buildLogCard(log, isDark);
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogCard(ActivityLog log, bool isDark) {
    final timeStr = AppDateFormat.formatDateTime(log.createdAt.millisecondsSinceEpoch);
    final iconData = _getActionIcon(log.action);
    final iconColor = _getActionColor(log.action, isDark);
    final description = _getActionDescription(log);

    final hasDiff = log.before != null && log.before!.isNotEmpty && log.after != null;

    return GlassCard(
      borderRadius: 16,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(iconData, color: iconColor, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            log.actorName.isNotEmpty ? log.actorName : 'Thành viên',
                            style: AppTextStyles.bodyMedium.copyWith(
                              fontWeight: FontWeight.bold,
                              color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          timeStr,
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 11,
                            color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: AppTextStyles.caption.copyWith(
                        color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (hasDiff) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (isDark ? Colors.black : Colors.white).withValues(alpha: isDark ? 0.25 : 0.5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: log.before!.keys.map((key) {
                  final oldVal = log.before![key];
                  final newVal = log.after?[key];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      '• ${_translateFieldKey(key)}: ${_formatDiffValue(key, oldVal)} → ${_formatDiffValue(key, newVal)}',
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 11,
                        color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  IconData _getActionIcon(String action) {
    switch (action) {
      case 'expense_add':
        return Icons.add_circle_outline_rounded;
      case 'expense_edit':
        return Icons.edit_note_rounded;
      case 'delete_request':
        return Icons.warning_amber_rounded;
      case 'delete_request_cancel':
        return Icons.close_rounded;
      case 'delete_approve':
        return Icons.delete_forever_rounded;
      case 'delete_reject':
        return Icons.check_circle_outline_rounded;
      case 'member_join':
        return Icons.person_add_alt_1_rounded;
      case 'member_leave':
        return Icons.exit_to_app_rounded;
      case 'member_remove':
        return Icons.person_remove_rounded;
      case 'owner_transfer':
        return Icons.swap_horiz_rounded;
      case 'invite_created':
        return Icons.qr_code_rounded;
      default:
        return Icons.info_outline_rounded;
    }
  }

  Color _getActionColor(String action, bool isDark) {
    switch (action) {
      case 'expense_add':
      case 'member_join':
        return isDark ? AppColors.darkSuccess : AppColors.lightSuccess;
      case 'delete_approve':
      case 'member_remove':
        return isDark ? AppColors.darkDanger : AppColors.lightDanger;
      case 'delete_request':
        return Colors.orange;
      case 'delete_reject':
        return Colors.teal;
      case 'expense_edit':
      case 'owner_transfer':
      default:
        return isDark ? AppColors.darkAccent : AppColors.lightAccent;
    }
  }

  String _getActionDescription(ActivityLog log) {
    final title = log.title ?? '';
    final amount = log.amountVnd != null ? MoneyFormat.format(log.amountVnd!) : '';

    switch (log.action) {
      case 'expense_add':
        return 'Đã thêm khoản chi "$title" ($amount)';
      case 'expense_edit':
        return 'Đã chỉnh sửa khoản chi "$title"';
      case 'delete_request':
        return 'Đã gửi yêu cầu xóa khoản chi "$title"';
      case 'delete_request_cancel':
        return 'Đã hủy yêu cầu xóa khoản chi "$title"';
      case 'delete_approve':
        return 'Trưởng sổ đã duyệt xóa khoản chi "$title"';
      case 'delete_reject':
        return 'Trưởng sổ đã giữ lại khoản chi "$title"';
      case 'member_join':
        return 'Đã tham gia sổ chi tiêu';
      case 'member_leave':
        return 'Đã rời khỏi sổ chi tiêu';
      case 'member_remove':
        return 'Đã xóa "$title" khỏi sổ';
      case 'owner_transfer':
        return 'Đã chuyển quyền trưởng sổ';
      case 'invite_created':
        return 'Đã tạo mã mời thành viên';
      case 'ledger_create':
        return 'Đã tạo sổ chi tiêu "$title"';
      case 'ledger_rename':
        return 'Đã đổi tên sổ thành "$title"';
      default:
        return title.isNotEmpty ? 'Hoạt động: $title' : 'Hoạt động mới';
    }
  }

  String _translateFieldKey(String key) {
    switch (key) {
      case 'title':
        return 'Tên';
      case 'amountVnd':
        return 'Số tiền';
      case 'category':
        return 'Danh mục';
      case 'note':
        return 'Ghi chú';
      case 'address':
        return 'Địa điểm';
      case 'takenAt':
        return 'Thời gian';
      default:
        return key;
    }
  }

  String _formatDiffValue(String key, dynamic val) {
    if (val == null) return '(trống)';
    if (key == 'amountVnd' && val is num) {
      return MoneyFormat.format(val.toInt());
    }
    if (key == 'takenAt' && val is num) {
      return AppDateFormat.formatDateTime(val.toInt());
    }
    return val.toString();
  }
}
