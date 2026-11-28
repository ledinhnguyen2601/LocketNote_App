import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../data/local_db.dart';
import '../models/activity_log.dart';
import '../models/ledger.dart';

class LedgerService {
  final FirebaseFirestore? firestore;
  final Database? mockDb;

  static final StreamController<void> _changesController =
      StreamController<void>.broadcast();

  static Stream<void> get changes => _changesController.stream;

  static void notifyChanged() {
    if (!_changesController.isClosed) {
      _changesController.add(null);
    }
  }

  LedgerService({this.firestore, this.mockDb});

  Future<Database> get _db async => mockDb ?? await LocalDb.database;

  FirebaseFirestore? get _fs {
    if (firestore != null) return firestore;
    try {
      if (Firebase.apps.isNotEmpty) {
        return FirebaseFirestore.instance;
      }
    } catch (_) {}
    return null;
  }

  /// Creates a shared ledger (max 50 chars, max 5 members).
  Future<Ledger> createSharedLedger({
    required String name,
    required String ownerUid,
    required String ownerName,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 50) {
      throw ArgumentError('Tên sổ phải từ 1 đến 50 ký tự');
    }

    final ledger = Ledger.createShared(
      name: trimmed,
      ownerUid: ownerUid,
      ownerName: ownerName,
    );

    final db = await _db;
    await db.insert(
      LocalDb.tableLedgers,
      ledger.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    if (_fs != null) {
      int attempts = 0;
      const maxAttempts = 3;
      while (attempts < maxAttempts) {
        attempts++;
        try {
          await _fs!.collection('ledgers').doc(ledger.id).set(ledger.toFirestoreMap()).timeout(const Duration(seconds: 10));
          final log = ActivityLog.create(
            ledgerId: ledger.id,
            actorUid: ownerUid,
            actorName: ownerName,
            action: 'ledger_create',
            title: ledger.name,
          );
          await _logAction(log);
          break;
        } catch (e) {
          if (attempts >= maxAttempts) {
            // Offline-first: saved locally, will be synced by SyncEngine
          } else {
            await Future.delayed(Duration(milliseconds: 500 * attempts));
          }
        }
      }
    }

    notifyChanged();
    return ledger;
  }

  /// Queries all ledgers the user belongs to from local SQLite.
  Future<List<Ledger>> getLocalUserLedgers(String uid) async {
    final db = await _db;
    final rows = await db.query(
      LocalDb.tableLedgers,
      orderBy: 'createdAt ASC',
    );
    final all = rows.map((r) => Ledger.fromMap(r)).toList();
    return all.where((l) => l.isMember(uid) || l.isOwner(uid)).toList();
  }

  /// Merges a cloud ledger document into local SQLite, preserving [lastPulledAt]
  /// and applying last-write-wins by [updatedAt].
  Future<bool> mergeCloudLedger(Ledger cloudLedger) async {
    final db = await _db;
    final existingRows = await db.query(
      LocalDb.tableLedgers,
      where: 'id = ?',
      whereArgs: [cloudLedger.id],
      limit: 1,
    );

    DateTime? preservedLastPulledAt;
    if (existingRows.isNotEmpty) {
      final localLedger = Ledger.fromMap(existingRows.first);
      preservedLastPulledAt = localLedger.lastPulledAt;
      if (localLedger.updatedAt.isAfter(cloudLedger.updatedAt)) {
        return false;
      }
    }

    final toSave = cloudLedger.copyWith(lastPulledAt: preservedLastPulledAt);
    await db.insert(
      LocalDb.tableLedgers,
      toSave.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return true;
  }

  /// Synchronizes user ledgers from Firestore into SQLite.
  Future<List<Ledger>> syncUserLedgersFromCloud(String uid) async {
    if (_fs == null) {
      return getLocalUserLedgers(uid);
    }

    try {
      final snap = await _fs!
          .collection('ledgers')
          .where('memberUids', arrayContains: uid)
          .get()
          .timeout(const Duration(seconds: 15));

      for (final doc in snap.docs) {
        final cloudLedger = Ledger.fromFirestoreMap(doc.data(), doc.id);
        await mergeCloudLedger(cloudLedger);
      }
      notifyChanged();
    } catch (_) {}

    return getLocalUserLedgers(uid);
  }

  /// Watches user ledgers reactively.
  Stream<List<Ledger>> watchUserLedgers(String uid) async* {
    yield await getLocalUserLedgers(uid);

    // Initial background cloud sync
    unawaited(syncUserLedgersFromCloud(uid));

    // Yield on local changes
    await for (final _ in changes) {
      yield await getLocalUserLedgers(uid);
    }
  }

  /// Gets a specific ledger by id.
  Future<Ledger?> getLedgerById(String ledgerId) async {
    final db = await _db;
    final rows = await db.query(
      LocalDb.tableLedgers,
      where: 'id = ?',
      whereArgs: [ledgerId],
      limit: 1,
    );

    if (rows.isNotEmpty) {
      return Ledger.fromMap(rows.first);
    }

    if (_fs != null) {
      try {
        final doc = await _fs!.collection('ledgers').doc(ledgerId).get();
        if (doc.exists && doc.data() != null) {
          final ledger = Ledger.fromFirestoreMap(doc.data()!, doc.id);
          await db.insert(
            LocalDb.tableLedgers,
            ledger.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          return ledger;
        }
      } catch (_) {}
    }

    if (ledgerId.startsWith('personal_')) {
      final ownerUid = ledgerId.replaceFirst('personal_', '');
      return Ledger.personal(uid: ownerUid, displayName: 'Tôi');
    }

    return null;
  }

  /// Updates ledger name (owner only, 1..50 chars).
  Future<void> renameLedger({
    required String ledgerId,
    required String ownerUid,
    required String newName,
  }) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty || trimmed.length > 50) {
      throw ArgumentError('Tên sổ phải từ 1 đến 50 ký tự');
    }

    final ledger = await getLedgerById(ledgerId);
    if (ledger == null) throw StateError('Không tìm thấy sổ chi tiêu');
    if (!ledger.isOwner(ownerUid)) {
      throw StateError('Chỉ trưởng sổ mới có quyền đổi tên sổ');
    }

    final updated = ledger.copyWith(
      name: trimmed,
      updatedAt: DateTime.now().toUtc(),
    );

    final db = await _db;
    await db.update(
      LocalDb.tableLedgers,
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [ledgerId],
    );

    if (_fs != null) {
      try {
        await _fs!.collection('ledgers').doc(ledgerId).update({
          'name': trimmed,
          'updatedAt': updated.updatedAt.millisecondsSinceEpoch,
        });
        final log = ActivityLog.create(
          ledgerId: ledgerId,
          actorUid: ownerUid,
          actorName: ledger.members[ownerUid]?.name ?? 'Trưởng sổ',
          action: 'ledger_rename',
          title: trimmed,
          before: {'name': ledger.name},
          after: {'name': trimmed},
        );
        await _logAction(log);
      } catch (_) {}
    }

    notifyChanged();
  }

  /// Regular member voluntarily leaves shared ledger.
  Future<void> leaveLedger({
    required String ledgerId,
    required String uid,
    required String userName,
  }) async {
    final ledger = await getLedgerById(ledgerId);
    if (ledger == null) return;
    if (ledger.isOwner(uid)) {
      throw StateError(
        'Trưởng sổ không thể rời sổ. Hãy chuyển quyền trưởng sổ trước.',
      );
    }
    if (!ledger.isMember(uid)) return;

    final updatedUids = List<String>.from(ledger.memberUids)..remove(uid);
    final updatedMembers = Map<String, LedgerMember>.from(ledger.members)
      ..remove(uid);

    final updated = ledger.copyWith(
      memberUids: updatedUids,
      members: updatedMembers,
      updatedAt: DateTime.now().toUtc(),
    );

    final db = await _db;
    await db.update(
      LocalDb.tableLedgers,
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [ledgerId],
    );

    if (_fs != null) {
      try {
        await _fs!.collection('ledgers').doc(ledgerId).update({
          'memberUids': updatedUids,
          'members': updatedMembers.map(
            (k, v) => MapEntry(k, v.toFirestoreMap()),
          ),
          'updatedAt': updated.updatedAt.millisecondsSinceEpoch,
        });
        final log = ActivityLog.create(
          ledgerId: ledgerId,
          actorUid: uid,
          actorName: userName,
          action: 'member_leave',
        );
        await _logAction(log);
      } catch (_) {}
    }

    notifyChanged();
  }

  /// Owner transfers ownership to another member.
  Future<void> transferOwnership({
    required String ledgerId,
    required String currentOwnerUid,
    required String currentOwnerName,
    required String newOwnerUid,
    required String newOwnerName,
  }) async {
    final ledger = await getLedgerById(ledgerId);
    if (ledger == null) throw StateError('Không tìm thấy sổ chi tiêu');
    if (!ledger.isOwner(currentOwnerUid)) {
      throw StateError(
        'Chỉ trưởng sổ hiện tại mới có quyền chuyển quyền trưởng sổ',
      );
    }
    if (!ledger.isMember(newOwnerUid)) {
      throw ArgumentError('Người được chỉ định phải là thành viên của sổ');
    }

    final updatedMembers = Map<String, LedgerMember>.from(ledger.members);
    final oldOwnerMember = updatedMembers[currentOwnerUid];
    if (oldOwnerMember != null) {
      updatedMembers[currentOwnerUid] = oldOwnerMember.copyWith(role: 'member');
    }

    final newOwnerMember = updatedMembers[newOwnerUid];
    if (newOwnerMember != null) {
      updatedMembers[newOwnerUid] = newOwnerMember.copyWith(role: 'owner');
    }

    final updated = ledger.copyWith(
      ownerUid: newOwnerUid,
      members: updatedMembers,
      updatedAt: DateTime.now().toUtc(),
    );

    final db = await _db;
    await db.update(
      LocalDb.tableLedgers,
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [ledgerId],
    );

    if (_fs != null) {
      try {
        await _fs!.collection('ledgers').doc(ledgerId).update({
          'ownerUid': newOwnerUid,
          'members': updatedMembers.map(
            (k, v) => MapEntry(k, v.toFirestoreMap()),
          ),
          'updatedAt': updated.updatedAt.millisecondsSinceEpoch,
        });
        final log = ActivityLog.create(
          ledgerId: ledgerId,
          actorUid: currentOwnerUid,
          actorName: currentOwnerName,
          action: 'owner_transfer',
          before: {'ownerUid': currentOwnerUid, 'ownerName': currentOwnerName},
          after: {'ownerUid': newOwnerUid, 'ownerName': newOwnerName},
        );
        await _logAction(log);
      } catch (_) {}
    }

    notifyChanged();
  }

  /// Owner removes a member from shared ledger.
  Future<void> removeMember({
    required String ledgerId,
    required String ownerUid,
    required String targetUid,
    required String targetName,
  }) async {
    final ledger = await getLedgerById(ledgerId);
    if (ledger == null) throw StateError('Không tìm thấy sổ chi tiêu');
    if (!ledger.isOwner(ownerUid)) {
      throw StateError('Chỉ trưởng sổ mới có quyền xóa thành viên');
    }
    if (targetUid == ownerUid) {
      throw StateError(
        'Không thể tự xóa chính mình khỏi sổ. Hãy chuyển quyền trưởng sổ trước.',
      );
    }
    if (!ledger.isMember(targetUid)) return;

    final updatedUids = List<String>.from(ledger.memberUids)..remove(targetUid);
    final updatedMembers = Map<String, LedgerMember>.from(ledger.members)
      ..remove(targetUid);

    final updated = ledger.copyWith(
      memberUids: updatedUids,
      members: updatedMembers,
      updatedAt: DateTime.now().toUtc(),
    );

    final db = await _db;
    await db.update(
      LocalDb.tableLedgers,
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [ledgerId],
    );

    if (_fs != null) {
      try {
        await _fs!.collection('ledgers').doc(ledgerId).update({
          'memberUids': updatedUids,
          'members': updatedMembers.map(
            (k, v) => MapEntry(k, v.toFirestoreMap()),
          ),
          'updatedAt': updated.updatedAt.millisecondsSinceEpoch,
        });
        final log = ActivityLog.create(
          ledgerId: ledgerId,
          actorUid: ownerUid,
          actorName: ledger.members[ownerUid]?.name ?? 'Trưởng sổ',
          action: 'member_remove',
          title: targetName,
          after: {'removedUid': targetUid, 'removedName': targetName},
        );
        await _logAction(log);
      } catch (_) {}
    }

    notifyChanged();
  }

  Future<void> _logAction(ActivityLog log) async {
    try {
      final db = await _db;
      await db.insert(
        LocalDb.tableActivityLogs,
        log.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      if (_fs != null) {
        await _fs!
            .collection('ledgers')
            .doc(log.ledgerId)
            .collection('logs')
            .doc(log.id)
            .set(log.toFirestoreMap());
      }
    } catch (_) {}
  }
}

final ledgerServiceProvider = Provider<LedgerService>((ref) {
  return LedgerService();
});
