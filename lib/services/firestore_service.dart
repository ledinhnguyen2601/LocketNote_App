import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/activity_log.dart';
import '../models/expense.dart';
import '../models/ledger.dart';

class SyncException implements Exception {
  final String path;
  final String operation;
  final String code;
  final String message;
  final List<String> fieldNames;

  const SyncException({
    required this.path,
    required this.operation,
    required this.code,
    required this.message,
    this.fieldNames = const [],
  });

  @override
  String toString() => '[$code] $path ($operation): $message';
}

class LedgerAccessStatus {
  final String ledgerId;
  final bool hasLedgerAccess;
  final bool hasExpenseAccess;
  final String? ledgerError;
  final String? expenseError;

  const LedgerAccessStatus({
    required this.ledgerId,
    required this.hasLedgerAccess,
    required this.hasExpenseAccess,
    this.ledgerError,
    this.expenseError,
  });

  bool get isSuccess => hasLedgerAccess && hasExpenseAccess;

  String get summary {
    if (isSuccess) return 'Quyền sổ & khoản chi: Hợp lệ';
    if (!hasLedgerAccess && !hasExpenseAccess) {
      return 'Không có quyền truy cập sổ và khoản chi: ${ledgerError ?? expenseError}';
    }
    if (!hasLedgerAccess) return 'Lỗi truy cập sổ: $ledgerError';
    return 'Lỗi truy cập khoản chi: $expenseError';
  }
}

class FirestoreService {
  final FirebaseFirestore? _firestore;

  // ignore: prefer_initializing_formals
  FirestoreService({FirebaseFirestore? firestore}) : _firestore = firestore {
    _configureSettings();
  }

  void _configureSettings() {
    try {
      if (Firebase.apps.isNotEmpty) {
        final fs = _firestore ?? FirebaseFirestore.instance;
        // Limit Firestore cache to 10 MB (Part 5.3)
        fs.settings = const Settings(
          persistenceEnabled: true,
          cacheSizeBytes: 10 * 1024 * 1024,
        );
      }
    } catch (_) {}
  }

  bool get isAvailable {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  FirebaseFirestore? get _instance {
    if (!isAvailable) return null;
    return _firestore ?? FirebaseFirestore.instance;
  }

  /// Ensures that the parent ledger document exists in Firestore (R2).
  /// If it does not exist, writes the ledger document.
  Future<void> ensureLedgerExists(Ledger ledger, {int maxRetries = 3}) async {
    final fs = _instance;
    if (fs == null) return;

    final docRef = fs.collection('ledgers').doc(ledger.id);
    try {
      final docSnap = await docRef.get().timeout(const Duration(seconds: 10));
      if (docSnap.exists) {
        return;
      }
    } catch (_) {
      // If reading fails or doc does not exist, proceed to create/set
    }

    final data = ledger.toFirestoreMap();
    final path = 'ledgers/${ledger.id}';
    final op = 'set';
    final fieldNames = data.keys.toList();

    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        await docRef.set(data, SetOptions(merge: true)).timeout(
          const Duration(seconds: 15),
          onTimeout: () => throw Exception('Hết thời gian tạo sổ trên Firestore (15s)'),
        );
        return;
      } on FirebaseException catch (e) {
        if (attempt == maxRetries || e.code == 'permission-denied') {
          debugPrint('[SYNC] path: $path, operation: $op, code: ${e.code}, fields: ${fieldNames.join(", ")}');
          throw SyncException(
            path: path,
            operation: op,
            code: e.code,
            message: e.message ?? e.toString(),
            fieldNames: fieldNames,
          );
        }
        await Future.delayed(Duration(milliseconds: 500 * attempt));
      } catch (e) {
        if (attempt == maxRetries) {
          debugPrint('[SYNC] path: $path, operation: $op, code: unknown, fields: ${fieldNames.join(", ")}');
          rethrow;
        }
        await Future.delayed(Duration(milliseconds: 500 * attempt));
      }
    }
  }

  /// Read-only check method checking ledger document and first expense access (R2).
  Future<LedgerAccessStatus> checkLedgerAccess(String ledgerId) async {
    final fs = _instance;
    if (fs == null) {
      return LedgerAccessStatus(
        ledgerId: ledgerId,
        hasLedgerAccess: true,
        hasExpenseAccess: true,
      );
    }

    bool hasLedger = false;
    String? ledgerErr;
    try {
      final docSnap = await fs.collection('ledgers').doc(ledgerId).get().timeout(const Duration(seconds: 10));
      if (docSnap.exists) {
        hasLedger = true;
      } else {
        hasLedger = false;
        ledgerErr = 'Sổ không tồn tại trên Firestore';
      }
    } on FirebaseException catch (e) {
      hasLedger = false;
      ledgerErr = '[${e.code}] ${e.message ?? e.toString()}';
    } catch (e) {
      hasLedger = false;
      ledgerErr = e.toString();
    }

    bool hasExpense = false;
    String? expenseErr;
    try {
      await fs.collection('ledgers').doc(ledgerId).collection('expenses').limit(1).get().timeout(const Duration(seconds: 10));
      hasExpense = true;
    } on FirebaseException catch (e) {
      hasExpense = false;
      expenseErr = '[${e.code}] ${e.message ?? e.toString()}';
    } catch (e) {
      hasExpense = false;
      expenseErr = e.toString();
    }

    return LedgerAccessStatus(
      ledgerId: ledgerId,
      hasLedgerAccess: hasLedger,
      hasExpenseAccess: hasExpense,
      ledgerError: ledgerErr,
      expenseError: expenseErr,
    );
  }

  /// Writes an expense to locketnote_users/{uid}/expenses/{id} with set(merge) (Part 4.5 & 5.3).
  Future<void> saveExpense(String uid, Expense expense) async {
    final fs = _instance;
    if (fs == null) {
      debugPrint('FirestoreService: Offline mock mode, skipped Firestore write');
      return;
    }

    final docRef = fs.collection('locketnote_users').doc(uid).collection('expenses').doc(expense.id);
    final data = expense.toFirestoreMap();
    data['syncedAt'] = FieldValue.serverTimestamp();
    final path = 'locketnote_users/$uid/expenses/${expense.id}';
    final op = 'set(merge: true)';
    final fieldNames = data.keys.toList();

    try {
      await docRef.set(data, SetOptions(merge: true)).timeout(
        const Duration(seconds: 15),
        onTimeout: () => throw Exception('Hết thời gian lưu Firestore (15s)'),
      );
    } on FirebaseException catch (e) {
      debugPrint('[SYNC] path: $path, operation: $op, code: ${e.code}, fields: ${fieldNames.join(", ")}');
      throw SyncException(
        path: path,
        operation: op,
        code: e.code,
        message: e.message ?? e.toString(),
        fieldNames: fieldNames,
      );
    } catch (e) {
      debugPrint('[SYNC] path: $path, operation: $op, code: unknown, fields: ${fieldNames.join(", ")}');
      rethrow;
    }
  }

  /// Deletes an expense from locketnote_users/{uid}/expenses/{id} (Part 4.5 & 5.3).
  Future<void> deleteExpense(String uid, String expenseId) async {
    final fs = _instance;
    if (fs == null) return;

    final path = 'locketnote_users/$uid/expenses/$expenseId';
    final op = 'delete';

    try {
      final docRef = fs.collection('locketnote_users').doc(uid).collection('expenses').doc(expenseId);
      await docRef.delete().timeout(
        const Duration(seconds: 15),
        onTimeout: () => throw Exception('Hết thời gian xóa Firestore (15s)'),
      );
    } on FirebaseException catch (e) {
      debugPrint('[SYNC] path: $path, operation: $op, code: ${e.code}, fields: none');
      throw SyncException(
        path: path,
        operation: op,
        code: e.code,
        message: e.message ?? e.toString(),
      );
    } catch (e) {
      debugPrint('Firestore delete error (ignored if not found): $e');
    }
  }

  /// Writes an expense to ledgers/{ledgerId}/expenses/{expenseId} with set(merge) (G6, G7).
  Future<void> saveExpenseToLedger(String ledgerId, Expense expense) async {
    final fs = _instance;
    if (fs == null) {
      debugPrint('FirestoreService: Offline mock mode, skipped Firestore ledger write');
      return;
    }

    final docRef = fs
        .collection('ledgers')
        .doc(ledgerId)
        .collection('expenses')
        .doc(expense.id);

    final data = expense.toFirestoreMap();
    data['syncedAt'] = FieldValue.serverTimestamp();
    final path = 'ledgers/$ledgerId/expenses/${expense.id}';
    final op = 'set(merge: true)';
    final fieldNames = data.keys.toList();

    try {
      await docRef.set(data, SetOptions(merge: true)).timeout(
        const Duration(seconds: 15),
        onTimeout: () => throw Exception('Hết thời gian lưu Firestore (15s)'),
      );
    } on FirebaseException catch (e) {
      debugPrint('[SYNC] path: $path, operation: $op, code: ${e.code}, fields: ${fieldNames.join(", ")}');
      throw SyncException(
        path: path,
        operation: op,
        code: e.code,
        message: e.message ?? e.toString(),
        fieldNames: fieldNames,
      );
    } catch (e) {
      debugPrint('[SYNC] path: $path, operation: $op, code: unknown, fields: ${fieldNames.join(", ")}');
      rethrow;
    }
  }

  /// Deletes an expense from ledgers/{ledgerId}/expenses/{expenseId} (G6, G7).
  Future<void> deleteExpenseFromLedger(String ledgerId, String expenseId) async {
    final fs = _instance;
    if (fs == null) return;

    final path = 'ledgers/$ledgerId/expenses/$expenseId';
    final op = 'delete';

    try {
      final docRef = fs
          .collection('ledgers')
          .doc(ledgerId)
          .collection('expenses')
          .doc(expenseId);
      await docRef.delete().timeout(
        const Duration(seconds: 15),
        onTimeout: () => throw Exception('Hết thời gian xóa Firestore (15s)'),
      );
    } on FirebaseException catch (e) {
      debugPrint('[SYNC] path: $path, operation: $op, code: ${e.code}, fields: none');
      throw SyncException(
        path: path,
        operation: op,
        code: e.code,
        message: e.message ?? e.toString(),
      );
    } catch (e) {
      debugPrint('Firestore delete error on ledger $ledgerId (ignored if not found): $e');
    }
  }

  /// Catch-up query on resume & app start: fetches expenses updated after [lastPulledAt] (G7).
  Future<List<Expense>> catchUpExpenses(
    String ledgerId,
    int lastPulledAt, {
    bool throwOnError = false,
  }) async {
    final fs = _instance;
    if (fs == null) return [];

    try {
      final snapshot = await fs
          .collection('ledgers')
          .doc(ledgerId)
          .collection('expenses')
          .where('updatedAt', isGreaterThan: lastPulledAt)
          .get()
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () => throw Exception('Hết thời gian truy vấn bù Firestore (15s)'),
          );

      return snapshot.docs.map((doc) {
        return Expense.fromFirestoreMap(doc.data(), doc.id);
      }).toList();
    } catch (e) {
      debugPrint('FirestoreService catchUpExpenses error: $e');
      if (throwOnError) rethrow;
      return [];
    }
  }

  /// Fetches all ledgers where [uid] is in memberUids.
  Future<List<Ledger>> fetchUserLedgers(String uid) async {
    final fs = _instance;
    if (fs == null) return [];

    final snapshot = await fs
        .collection('ledgers')
        .where('memberUids', arrayContains: uid)
        .get()
        .timeout(const Duration(seconds: 15));

    return snapshot.docs
        .map((doc) => Ledger.fromFirestoreMap(doc.data(), doc.id))
        .toList();
  }

  /// Fetches a single ledger document by [ledgerId].
  Future<Ledger?> fetchLedger(String ledgerId) async {
    final fs = _instance;
    if (fs == null) return null;

    final doc = await fs
        .collection('ledgers')
        .doc(ledgerId)
        .get()
        .timeout(const Duration(seconds: 15));

    if (!doc.exists || doc.data() == null) return null;
    return Ledger.fromFirestoreMap(doc.data()!, doc.id);
  }

  /// Stream of ledger documents where [uid] is in memberUids while app is in foreground.
  Stream<List<Ledger>> watchUserLedgers(String uid) {
    final fs = _instance;
    if (fs == null) return const Stream.empty();

    return fs
        .collection('ledgers')
        .where('memberUids', arrayContains: uid)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => Ledger.fromFirestoreMap(doc.data(), doc.id))
          .toList();
    });
  }

  /// Catch-up query for activity logs created after [lastPulledAt].
  Future<List<ActivityLog>> catchUpActivityLogs(
    String ledgerId,
    int lastPulledAt, {
    bool throwOnError = false,
  }) async {
    final fs = _instance;
    if (fs == null) return [];

    try {
      final snapshot = await fs
          .collection('ledgers')
          .doc(ledgerId)
          .collection('logs')
          .where('createdAt', isGreaterThan: lastPulledAt)
          .get()
          .timeout(const Duration(seconds: 15));

      return snapshot.docs
          .map((doc) => ActivityLog.fromFirestoreMap(doc.data(), doc.id))
          .toList();
    } catch (e) {
      debugPrint('FirestoreService catchUpActivityLogs error: $e');
      if (throwOnError) rethrow;
      return [];
    }
  }

  /// Stream of activity logs for a ledger while app is in foreground.
  Stream<List<ActivityLog>> watchLedgerLogs(String ledgerId, {int limit = 100}) {
    final fs = _instance;
    if (fs == null) return const Stream.empty();

    return fs
        .collection('ledgers')
        .doc(ledgerId)
        .collection('logs')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => ActivityLog.fromFirestoreMap(doc.data(), doc.id))
          .toList();
    });
  }

  /// Stream of expense changes for the active ledger while app is in foreground (G7).
  Stream<List<Expense>> watchLedgerExpenses(String ledgerId) {
    final fs = _instance;
    if (fs == null) return const Stream.empty();

    return fs
        .collection('ledgers')
        .doc(ledgerId)
        .collection('expenses')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        return Expense.fromFirestoreMap(doc.data(), doc.id);
      }).toList();
    });
  }

  /// Writes an immutable activity log entry to ledgers/{ledgerId}/logs/{logId} (G4).
  Future<void> saveActivityLog(ActivityLog log) async {
    final fs = _instance;
    if (fs == null) return;

    try {
      await fs
          .collection('ledgers')
          .doc(log.ledgerId)
          .collection('logs')
          .doc(log.id)
          .set(log.toFirestoreMap())
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      debugPrint('FirestoreService saveActivityLog error: $e');
    }
  }

  /// Fetches newest activity logs from ledgers/{ledgerId}/logs (G4).
  Future<List<ActivityLog>> fetchActivityLogs(String ledgerId, {int limit = 100}) async {
    final fs = _instance;
    if (fs == null) return [];

    try {
      final snapshot = await fs
          .collection('ledgers')
          .doc(ledgerId)
          .collection('logs')
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .get()
          .timeout(const Duration(seconds: 15));

      return snapshot.docs.map((doc) {
        return ActivityLog.fromFirestoreMap(doc.data(), doc.id);
      }).toList();
    } catch (e) {
      debugPrint('FirestoreService fetchActivityLogs error: $e');
      return [];
    }
  }

  /// Restores records from Firestore for a new device / reinstall (Part 3.7).
  /// Paginated 100 per page, newest first.
  Future<List<Expense>> fetchExpensesForRestore(
    String uid, {
    DocumentSnapshot? startAfterDoc,
    int limit = 100,
  }) async {
    final fs = _instance;
    if (fs == null) return [];

    Query query = fs
        .collection('locketnote_users')
        .doc(uid)
        .collection('expenses')
        .where('deleted', isEqualTo: false)
        .orderBy('takenAt', descending: true)
        .limit(limit);

    if (startAfterDoc != null) {
      query = query.startAfterDocument(startAfterDoc);
    }

    final snapshot = await query.get().timeout(
      const Duration(seconds: 20),
      onTimeout: () => throw Exception('Hết thời gian khôi phục dữ liệu từ đám mây (20s)'),
    );

    final List<Expense> restored = [];
    for (final doc in snapshot.docs) {
      final data = doc.data() as Map<String, dynamic>? ?? {};
      final exp = Expense(
        id: doc.id,
        title: (data['title'] as String?) ?? 'Khoản chi',
        amountVnd: (data['amountVnd'] as num?)?.toInt() ?? 0,
        category: (data['category'] as String?) ?? 'Khác',
        note: data['note'] as String?,
        takenAt: (data['takenAt'] as num?)?.toInt() ?? DateTime.now().toUtc().millisecondsSinceEpoch,
        lat: (data['lat'] as num?)?.toDouble(),
        lng: (data['lng'] as num?)?.toDouble(),
        address: data['address'] as String?,
        imageUrl: data['imageUrl'] as String?,
        imageDeleteUrl: data['imageDeleteUrl'] as String?,
        thumbUrl: data['thumbUrl'] as String?,
        syncStatus: 'synced',
        retryCount: 0,
        lastError: null,
        deleted: (data['deleted'] as bool?) ?? false,
        createdAt: (data['createdAt'] as num?)?.toInt() ?? DateTime.now().toUtc().millisecondsSinceEpoch,
        updatedAt: (data['updatedAt'] as num?)?.toInt() ?? DateTime.now().toUtc().millisecondsSinceEpoch,
      );
      restored.add(exp);
    }
    return restored;
  }
}

final firestoreServiceProvider = Provider<FirestoreService>((ref) => FirestoreService());
