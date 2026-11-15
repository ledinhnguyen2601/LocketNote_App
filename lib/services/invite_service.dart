import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../data/local_db.dart';
import '../models/activity_log.dart';
import '../models/ledger.dart';
import 'ledger_service.dart';

class InvalidInviteCodeException implements Exception {
  final String message;
  const InvalidInviteCodeException([this.message = 'Mã mời không hợp lệ']);
  @override
  String toString() => message;
}

class InviteExpiredException implements Exception {
  final String message;
  const InviteExpiredException([
    this.message = 'Mã mời đã hết hạn hoặc không tồn tại',
  ]);
  @override
  String toString() => message;
}

class LedgerCapacityException implements Exception {
  final String message;
  const LedgerCapacityException([
    this.message = 'Sổ đã đủ tối đa 5 thành viên',
  ]);
  @override
  String toString() => message;
}

class AlreadyMemberException implements Exception {
  final String message;
  const AlreadyMemberException([
    this.message = 'Bạn đã là thành viên của sổ này',
  ]);
  @override
  String toString() => message;
}

class InviteInfo {
  final String code; // XXXX-XXXX
  final String ledgerId;
  final DateTime expiresAt;

  const InviteInfo({
    required this.code,
    required this.ledgerId,
    required this.expiresAt,
  });

  bool get isExpired => DateTime.now().toUtc().isAfter(expiresAt);

  Duration get remainingTime {
    final diff = expiresAt.difference(DateTime.now().toUtc());
    return diff.isNegative ? Duration.zero : diff;
  }
}

class InviteService {
  final FirebaseFirestore? firestore;
  final Database? mockDb;

  /// Crockford Base32 alphabet: exactly 32 chars, strictly excluding 0, 1, O, I.
  static const String alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  InviteService({this.firestore, this.mockDb});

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

  /// Normalizes user input into canonical XXXX-XXXX format.
  static String normalizeCode(String input) {
    final clean = input.replaceAll(RegExp(r'[\s\-_]'), '').toUpperCase();
    if (clean.length == 8) {
      return '${clean.substring(0, 4)}-${clean.substring(4, 8)}';
    }
    return clean;
  }

  /// Validates format against Crockford alphabet and XXXX-XXXX structure.
  static bool isValidFormat(String input) {
    final normalized = normalizeCode(input);
    if (normalized.length != 9 || normalized[4] != '-') return false;
    final chars = normalized.replaceAll('-', '');
    for (int i = 0; i < chars.length; i++) {
      if (!alphabet.contains(chars[i])) return false;
    }
    return true;
  }

  /// Generates a random 8-character Crockford code formatted as XXXX-XXXX.
  static String generateCodeString() {
    final rand = Random.secure();
    final p1 =
        List.generate(4, (_) => alphabet[rand.nextInt(alphabet.length)]).join();
    final p2 =
        List.generate(4, (_) => alphabet[rand.nextInt(alphabet.length)]).join();
    return '$p1-$p2';
  }

  /// Generates an invite code in Firestore with ~15m expiration (14m 50s for clock drift safety).
  Future<InviteInfo> generateInviteCode({
    required String ledgerId,
    required String ownerUid,
  }) async {
    final code = generateCodeString();
    // 14 minutes 50 seconds guarantees safety against server rule <= 16m even with device clock skew
    final expiresAt = DateTime.now().toUtc().add(
      const Duration(minutes: 14, seconds: 50),
    );

    if (_fs != null) {
      await _fs!.collection('invites').doc(code).set({
        'ledgerId': ledgerId,
        'createdBy': ownerUid,
        'expiresAt': Timestamp.fromDate(expiresAt),
        'createdAt': Timestamp.now(),
      });

      try {
        final log = ActivityLog.create(
          ledgerId: ledgerId,
          actorUid: ownerUid,
          actorName: 'Trưởng sổ',
          action: 'invite_created',
          title: code,
        );
        final db = await _db;
        await db.insert(
          LocalDb.tableActivityLogs,
          log.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      } catch (_) {}
    }

    return InviteInfo(code: code, ledgerId: ledgerId, expiresAt: expiresAt);
  }

  /// Cancels / deletes an invite code in Firestore.
  Future<void> cancelInviteCode(String code) async {
    final canonicalCode = normalizeCode(code);
    if (_fs != null) {
      try {
        await _fs!.collection('invites').doc(canonicalCode).delete();
      } catch (_) {}
    }
  }

  /// Joins a shared ledger using an invite code.
  Future<Ledger> joinLedgerWithCode({
    required String code,
    required String uid,
    required String displayName,
  }) async {
    final canonicalCode = normalizeCode(code);
    if (!isValidFormat(canonicalCode)) {
      throw const InvalidInviteCodeException(
        'Mã mời không đúng định dạng. Mã gồm 8 ký tự ví dụ ABCD-2345.',
      );
    }

    if (_fs == null) {
      throw const InviteExpiredException(
        'Cần có kết nối mạng để tham gia sổ nhóm.',
      );
    }

    // 1. Fetch invite document
    final inviteDoc =
        await _fs!.collection('invites').doc(canonicalCode).get();
    if (!inviteDoc.exists || inviteDoc.data() == null) {
      throw const InviteExpiredException('Mã mời không tồn tại hoặc đã bị hủy.');
    }

    final inviteData = inviteDoc.data()!;
    final ledgerId = inviteData['ledgerId'] as String;
    final expiresAtTimestamp = inviteData['expiresAt'] as Timestamp;
    final expiresAt = expiresAtTimestamp.toDate().toUtc();

    if (DateTime.now().toUtc().isAfter(expiresAt)) {
      throw const InviteExpiredException(
        'Mã mời đã hết hạn. Hãy yêu cầu trưởng sổ tạo mã mới.',
      );
    }

    // 2. Check local SQLite DB to prevent redundant join attempt without calling Firestore
    final db = await _db;
    final localRows = await db.query(
      LocalDb.tableLedgers,
      where: 'id = ?',
      whereArgs: [ledgerId],
      limit: 1,
    );
    if (localRows.isNotEmpty) {
      final localLedger = Ledger.fromMap(localRows.first);
      if (localLedger.isMember(uid)) {
        throw const AlreadyMemberException('Bạn đã là thành viên của sổ này.');
      }
    }

    // 3. Atomically update ledger on Firestore WITHOUT reading the ledger first (R1(e), R2).
    // Uses FieldValue.arrayUnion for memberUids, dot-path update for 'members.<uid>',
    // and joinCode for security rules validation.
    final now = DateTime.now().toUtc();
    final newMember = LedgerMember(
      name: displayName.trim().isNotEmpty ? displayName.trim() : 'Thành viên',
      role: 'member',
      joinedAt: now,
    );

    try {
      await _fs!.collection('ledgers').doc(ledgerId).update({
        'memberUids': FieldValue.arrayUnion([uid]),
        'members.$uid': newMember.toFirestoreMap(),
        'joinCode': canonicalCode,
        'updatedAt': now.millisecondsSinceEpoch,
      });
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw const LedgerCapacityException(
          'Không thể tham gia: Sổ đã đủ tối đa 5 thành viên hoặc bạn đã là thành viên.',
        );
      }
      rethrow;
    }

    // 4. Log member_join activity AFTER the join operation succeeds (R2)
    final log = ActivityLog.create(
      ledgerId: ledgerId,
      actorUid: uid,
      actorName: newMember.name,
      action: 'member_join',
    );
    try {
      await _fs!
          .collection('ledgers')
          .doc(ledgerId)
          .collection('logs')
          .doc(log.id)
          .set(log.toFirestoreMap());
      await db.insert(
        LocalDb.tableActivityLogs,
        log.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}

    // 5. Fetch updated ledger document from Firestore (now permitted as user is a member)
    // and persist to local SQLite
    Ledger updatedLedger;
    try {
      final docSnap = await _fs!.collection('ledgers').doc(ledgerId).get();
      if (docSnap.exists && docSnap.data() != null) {
        updatedLedger = Ledger.fromFirestoreMap(docSnap.data()!, docSnap.id);
      } else {
        throw Exception('Không tìm thấy sổ chi tiêu sau khi tham gia');
      }
    } catch (_) {
      // Fallback: construct local ledger model from invite metadata & joined member
      updatedLedger = Ledger(
        id: ledgerId,
        name: 'Sổ nhóm',
        ownerUid: inviteData['createdBy'] as String? ?? '',
        type: 'shared',
        memberUids: [uid],
        members: {uid: newMember},
        createdAt: now,
        updatedAt: now,
      );
    }

    await db.insert(
      LocalDb.tableLedgers,
      updatedLedger.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    LedgerService.notifyChanged();
    return updatedLedger;
  }
}

final inviteServiceProvider = Provider<InviteService>((ref) {
  return InviteService();
});
