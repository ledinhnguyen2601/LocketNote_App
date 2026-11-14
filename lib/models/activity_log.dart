import 'dart:convert';
import 'package:uuid/uuid.dart';

DateTime _parseDateTime(dynamic val) {
  if (val == null) return DateTime.now().toUtc();
  if (val is DateTime) return val.toUtc();
  if (val is int) return DateTime.fromMillisecondsSinceEpoch(val, isUtc: true);
  if (val is String) return DateTime.tryParse(val)?.toUtc() ?? DateTime.now().toUtc();
  try {
    return (val as dynamic).toDate().toUtc() as DateTime;
  } catch (_) {
    return DateTime.now().toUtc();
  }
}

class ActivityLog {
  final String id;
  final String ledgerId;
  final String actorUid;
  final String actorName;
  final String action; // expense_add, expense_edit, delete_request, delete_request_cancel, delete_approve, delete_reject, member_join, member_leave, member_remove, owner_transfer, invite_created
  final String? expenseId;
  final String? title;
  final int? amountVnd;
  final Map<String, dynamic>? before;
  final Map<String, dynamic>? after;
  final DateTime createdAt;

  const ActivityLog({
    required this.id,
    required this.ledgerId,
    required this.actorUid,
    required this.actorName,
    required this.action,
    this.expenseId,
    this.title,
    this.amountVnd,
    this.before,
    this.after,
    required this.createdAt,
  });

  factory ActivityLog.create({
    required String ledgerId,
    required String actorUid,
    required String actorName,
    required String action,
    String? expenseId,
    String? title,
    int? amountVnd,
    Map<String, dynamic>? before,
    Map<String, dynamic>? after,
    DateTime? createdAt,
  }) {
    return ActivityLog(
      id: const Uuid().v4(),
      ledgerId: ledgerId,
      actorUid: actorUid,
      actorName: actorName,
      action: action,
      expenseId: expenseId,
      title: title,
      amountVnd: amountVnd,
      before: before,
      after: after,
      createdAt: createdAt?.toUtc() ?? DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'ledgerId': ledgerId,
      'actorUid': actorUid,
      'actorName': actorName,
      'action': action,
      'expenseId': expenseId,
      'title': title,
      'amountVnd': amountVnd,
      'beforeJson': before != null ? jsonEncode(before) : null,
      'afterJson': after != null ? jsonEncode(after) : null,
      'createdAt': createdAt.millisecondsSinceEpoch,
    };
  }

  factory ActivityLog.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic>? beforeMap;
    if (map['beforeJson'] != null && map['beforeJson'] is String) {
      try {
        beforeMap = jsonDecode(map['beforeJson'] as String) as Map<String, dynamic>;
      } catch (_) {}
    } else if (map['before'] != null && map['before'] is Map) {
      beforeMap = Map<String, dynamic>.from(map['before'] as Map);
    }

    Map<String, dynamic>? afterMap;
    if (map['afterJson'] != null && map['afterJson'] is String) {
      try {
        afterMap = jsonDecode(map['afterJson'] as String) as Map<String, dynamic>;
      } catch (_) {}
    } else if (map['after'] != null && map['after'] is Map) {
      afterMap = Map<String, dynamic>.from(map['after'] as Map);
    }

    return ActivityLog(
      id: map['id'] as String,
      ledgerId: (map['ledgerId'] as String?) ?? '',
      actorUid: (map['actorUid'] as String?) ?? '',
      actorName: (map['actorName'] as String?) ?? '',
      action: (map['action'] as String?) ?? '',
      expenseId: map['expenseId'] as String?,
      title: map['title'] as String?,
      amountVnd: (map['amountVnd'] as num?)?.toInt(),
      before: beforeMap,
      after: afterMap,
      createdAt: _parseDateTime(map['createdAt']),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': id,
      'ledgerId': ledgerId,
      'actorUid': actorUid,
      'actorName': actorName,
      'action': action,
      'expenseId': expenseId,
      'title': title,
      'amountVnd': amountVnd,
      'before': before,
      'after': after,
      'createdAt': createdAt.millisecondsSinceEpoch,
    };
  }

  factory ActivityLog.fromFirestoreMap(Map<String, dynamic> map, String docId) {
    return ActivityLog(
      id: docId.isNotEmpty ? docId : ((map['id'] as String?) ?? ''),
      ledgerId: (map['ledgerId'] as String?) ?? '',
      actorUid: (map['actorUid'] as String?) ?? '',
      actorName: (map['actorName'] as String?) ?? '',
      action: (map['action'] as String?) ?? '',
      expenseId: map['expenseId'] as String?,
      title: map['title'] as String?,
      amountVnd: (map['amountVnd'] as num?)?.toInt(),
      before: map['before'] != null ? Map<String, dynamic>.from(map['before'] as Map) : null,
      after: map['after'] != null ? Map<String, dynamic>.from(map['after'] as Map) : null,
      createdAt: _parseDateTime(map['createdAt']),
    );
  }

  ActivityLog copyWith({
    String? id,
    String? ledgerId,
    String? actorUid,
    String? actorName,
    String? action,
    String? expenseId,
    String? title,
    int? amountVnd,
    Map<String, dynamic>? before,
    Map<String, dynamic>? after,
    DateTime? createdAt,
  }) {
    return ActivityLog(
      id: id ?? this.id,
      ledgerId: ledgerId ?? this.ledgerId,
      actorUid: actorUid ?? this.actorUid,
      actorName: actorName ?? this.actorName,
      action: action ?? this.action,
      expenseId: expenseId ?? this.expenseId,
      title: title ?? this.title,
      amountVnd: amountVnd ?? this.amountVnd,
      before: before ?? this.before,
      after: after ?? this.after,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ActivityLog &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          ledgerId == other.ledgerId &&
          actorUid == other.actorUid &&
          action == other.action &&
          createdAt.millisecondsSinceEpoch == other.createdAt.millisecondsSinceEpoch;

  @override
  int get hashCode =>
      id.hashCode ^
      ledgerId.hashCode ^
      actorUid.hashCode ^
      action.hashCode ^
      createdAt.millisecondsSinceEpoch.hashCode;
}
