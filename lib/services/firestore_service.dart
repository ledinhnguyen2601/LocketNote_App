import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../models/activity_log.dart';
import '../models/expense.dart';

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

    await docRef.set(data, SetOptions(merge: true)).timeout(
      const Duration(seconds: 15),
      onTimeout: () => throw Exception('Hết thời gian lưu Firestore (15s)'),
    );
  }

  /// Deletes an expense from locketnote_users/{uid}/expenses/{id} (Part 4.5 & 5.3).
  Future<void> deleteExpense(String uid, String expenseId) async {
    final fs = _instance;
    if (fs == null) return;

    try {
      final docRef = fs.collection('locketnote_users').doc(uid).collection('expenses').doc(expenseId);
      await docRef.delete().timeout(
        const Duration(seconds: 15),
        onTimeout: () => throw Exception('Hết thời gian xóa Firestore (15s)'),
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

    await docRef.set(data, SetOptions(merge: true)).timeout(
      const Duration(seconds: 15),
      onTimeout: () => throw Exception('Hết thời gian lưu Firestore (15s)'),
    );
  }

  /// Deletes an expense from ledgers/{ledgerId}/expenses/{expenseId} (G6, G7).
  Future<void> deleteExpenseFromLedger(String ledgerId, String expenseId) async {
    final fs = _instance;
    if (fs == null) return;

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
    } catch (e) {
      debugPrint('Firestore delete error on ledger $ledgerId (ignored if not found): $e');
    }
  }

  /// Catch-up query on resume & app start: fetches expenses updated after [lastPulledAt] (G7).
  Future<List<Expense>> catchUpExpenses(String ledgerId, int lastPulledAt) async {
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
      return [];
    }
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
