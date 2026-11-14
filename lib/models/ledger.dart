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

class LedgerMember {
  final String name;
  final String role; // 'owner' | 'member'
  final DateTime joinedAt;

  const LedgerMember({
    required this.name,
    required this.role,
    required this.joinedAt,
  });

  bool get isOwner => role == 'owner';
  bool get isMember => role == 'member';

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'role': role,
      'joinedAt': joinedAt.millisecondsSinceEpoch,
    };
  }

  factory LedgerMember.fromMap(Map<String, dynamic> map) {
    return LedgerMember(
      name: (map['name'] as String?) ?? '',
      role: (map['role'] as String?) ?? 'member',
      joinedAt: _parseDateTime(map['joinedAt']),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'name': name,
      'role': role,
      'joinedAt': joinedAt.millisecondsSinceEpoch,
    };
  }

  factory LedgerMember.fromFirestoreMap(Map<String, dynamic> map) {
    return LedgerMember.fromMap(map);
  }

  LedgerMember copyWith({
    String? name,
    String? role,
    DateTime? joinedAt,
  }) {
    return LedgerMember(
      name: name ?? this.name,
      role: role ?? this.role,
      joinedAt: joinedAt ?? this.joinedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LedgerMember &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          role == other.role &&
          joinedAt.millisecondsSinceEpoch == other.joinedAt.millisecondsSinceEpoch;

  @override
  int get hashCode => name.hashCode ^ role.hashCode ^ joinedAt.millisecondsSinceEpoch.hashCode;
}

class Ledger {
  final String id;
  final String name;
  final String ownerUid;
  final String type; // 'personal' | 'shared'
  final List<String> memberUids;
  final Map<String, LedgerMember> members;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastPulledAt;

  const Ledger({
    required this.id,
    required this.name,
    required this.ownerUid,
    required this.type,
    required this.memberUids,
    required this.members,
    required this.createdAt,
    required this.updatedAt,
    this.lastPulledAt,
  });

  factory Ledger.personal({
    required String uid,
    required String displayName,
    DateTime? createdAt,
  }) {
    final now = createdAt?.toUtc() ?? DateTime.now().toUtc();
    return Ledger(
      id: 'personal_$uid',
      name: 'Sổ cá nhân',
      ownerUid: uid,
      type: 'personal',
      memberUids: [uid],
      members: {
        uid: LedgerMember(
          name: displayName.trim().isNotEmpty ? displayName.trim() : 'Tôi',
          role: 'owner',
          joinedAt: now,
        ),
      },
      createdAt: now,
      updatedAt: now,
    );
  }

  factory Ledger.createShared({
    required String name,
    required String ownerUid,
    required String ownerName,
  }) {
    final now = DateTime.now().toUtc();
    return Ledger(
      id: const Uuid().v4(),
      name: name.trim(),
      ownerUid: ownerUid,
      type: 'shared',
      memberUids: [ownerUid],
      members: {
        ownerUid: LedgerMember(
          name: ownerName.trim().isNotEmpty ? ownerName.trim() : 'Trưởng sổ',
          role: 'owner',
          joinedAt: now,
        ),
      },
      createdAt: now,
      updatedAt: now,
    );
  }

  bool get isPersonal => type == 'personal';
  bool get isShared => type == 'shared';
  bool isOwner(String uid) => ownerUid == uid;
  bool isMember(String uid) => memberUids.contains(uid);
  int get memberCount => memberUids.length;
  LedgerMember? getMember(String uid) => members[uid];

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'ownerUid': ownerUid,
      'type': type,
      'memberUids': jsonEncode(memberUids),
      'membersJson': jsonEncode(members.map((k, v) => MapEntry(k, v.toMap()))),
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
      'lastPulledAt': lastPulledAt?.millisecondsSinceEpoch,
    };
  }

  factory Ledger.fromMap(Map<String, dynamic> map) {
    List<String> uids = [];
    if (map['memberUids'] is String) {
      try {
        uids = (jsonDecode(map['memberUids'] as String) as List).cast<String>();
      } catch (_) {
        uids = (map['memberUids'] as String).split(',').where((s) => s.isNotEmpty).toList();
      }
    } else if (map['memberUids'] is List) {
      uids = (map['memberUids'] as List).cast<String>();
    }

    Map<String, LedgerMember> mems = {};
    if (map['membersJson'] != null && map['membersJson'] is String) {
      try {
        final decoded = jsonDecode(map['membersJson'] as String) as Map<String, dynamic>;
        mems = decoded.map((k, v) => MapEntry(k, LedgerMember.fromMap(v as Map<String, dynamic>)));
      } catch (_) {}
    } else if (map['members'] != null && map['members'] is Map) {
      final raw = map['members'] as Map;
      mems = raw.map((k, v) => MapEntry(k.toString(), LedgerMember.fromMap(Map<String, dynamic>.from(v as Map))));
    }

    return Ledger(
      id: map['id'] as String,
      name: (map['name'] as String?) ?? '',
      ownerUid: (map['ownerUid'] as String?) ?? '',
      type: (map['type'] as String?) ?? 'personal',
      memberUids: uids,
      members: mems,
      createdAt: _parseDateTime(map['createdAt']),
      updatedAt: _parseDateTime(map['updatedAt']),
      lastPulledAt: map['lastPulledAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch((map['lastPulledAt'] as num).toInt(), isUtc: true)
          : null,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': id,
      'name': name,
      'ownerUid': ownerUid,
      'type': type,
      'memberUids': memberUids,
      'members': members.map((uid, member) => MapEntry(uid, member.toFirestoreMap())),
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory Ledger.fromFirestoreMap(Map<String, dynamic> map, String docId) {
    final uids = (map['memberUids'] as List?)?.map((e) => e.toString()).toList() ?? [];
    Map<String, LedgerMember> mems = {};
    if (map['members'] != null && map['members'] is Map) {
      final raw = map['members'] as Map;
      mems = raw.map((k, v) => MapEntry(
        k.toString(),
        LedgerMember.fromFirestoreMap(Map<String, dynamic>.from(v as Map)),
      ));
    }

    return Ledger(
      id: docId.isNotEmpty ? docId : ((map['id'] as String?) ?? ''),
      name: (map['name'] as String?) ?? '',
      ownerUid: (map['ownerUid'] as String?) ?? '',
      type: (map['type'] as String?) ?? 'personal',
      memberUids: uids,
      members: mems,
      createdAt: _parseDateTime(map['createdAt']),
      updatedAt: _parseDateTime(map['updatedAt']),
      lastPulledAt: null,
    );
  }

  Ledger copyWith({
    String? id,
    String? name,
    String? ownerUid,
    String? type,
    List<String>? memberUids,
    Map<String, LedgerMember>? members,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastPulledAt,
    bool clearLastPulledAt = false,
  }) {
    return Ledger(
      id: id ?? this.id,
      name: name ?? this.name,
      ownerUid: ownerUid ?? this.ownerUid,
      type: type ?? this.type,
      memberUids: memberUids ?? this.memberUids,
      members: members ?? this.members,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastPulledAt: clearLastPulledAt ? null : (lastPulledAt ?? this.lastPulledAt),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Ledger &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          ownerUid == other.ownerUid &&
          type == other.type &&
          createdAt.millisecondsSinceEpoch == other.createdAt.millisecondsSinceEpoch &&
          updatedAt.millisecondsSinceEpoch == other.updatedAt.millisecondsSinceEpoch &&
          lastPulledAt?.millisecondsSinceEpoch == other.lastPulledAt?.millisecondsSinceEpoch;

  @override
  int get hashCode =>
      id.hashCode ^
      name.hashCode ^
      ownerUid.hashCode ^
      type.hashCode ^
      createdAt.millisecondsSinceEpoch.hashCode ^
      updatedAt.millisecondsSinceEpoch.hashCode;
}
