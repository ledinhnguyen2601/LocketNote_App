import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/expense_repository.dart';
import '../data/local_db.dart';
import '../models/activity_log.dart';
import '../models/app_settings.dart';
import '../models/expense.dart';
import '../models/ledger.dart';
import 'auth_service.dart';
import 'firestore_service.dart';
import 'imgbb_service.dart';
import 'location_service.dart';

enum MergeOutcome {
  applyIncoming,
  keepLocal,
  deleteLocal,
}

class MergeEngine {
  /// Evaluates merge between existing [local] record and [incoming] cloud record according to G7 rules:
  /// - Last-write-wins by updatedAt.
  /// - Authoritative deleteRequest and real deletes (deleted == true).
  static MergeOutcome evaluate({
    required Expense? local,
    required Expense incoming,
  }) {
    if (local == null) {
      if (incoming.deleted) return MergeOutcome.keepLocal;
      return MergeOutcome.applyIncoming;
    }

    // 1. Authoritative real deletes: incoming deleted wins over any local modification
    if (incoming.deleted) {
      return MergeOutcome.deleteLocal;
    }

    // 2. Incoming deleteRequest is authoritative over normal local updates
    if (incoming.hasDeleteRequest && !local.hasDeleteRequest) {
      return MergeOutcome.applyIncoming;
    }

    // 3. Local has deleteRequest but incoming does not:
    // If incoming was updated at or after local request (e.g. owner resolution or requester cancellation in cloud), incoming wins.
    // If local was updated more recently (e.g. pending local delete request), keep local.
    if (!incoming.hasDeleteRequest && local.hasDeleteRequest) {
      if (incoming.updatedAt >= local.updatedAt) {
        return MergeOutcome.applyIncoming;
      }
      return MergeOutcome.keepLocal;
    }

    // 4. Default: Last-write-wins by updatedAt
    if (incoming.updatedAt >= local.updatedAt) {
      return MergeOutcome.applyIncoming;
    }
    return MergeOutcome.keepLocal;
  }
}

enum SyncEngineState {
  idle,
  syncing,
  error,
}

class SyncStatusInfo {
  final SyncEngineState state;
  final int pendingCount;
  final String? lastMessage;
  final String? lastError;

  const SyncStatusInfo({
    this.state = SyncEngineState.idle,
    this.pendingCount = 0,
    this.lastMessage,
    this.lastError,
  });
}

class SyncEngine {
  final ExpenseRepository _repo;
  final ImgbbService _imgbb;
  final FirestoreService _firestore;
  final Connectivity _connectivity;

  bool _isSyncing = false;
  SyncStatusInfo _currentStatus = const SyncStatusInfo();
  final StreamController<SyncStatusInfo> _statusController = StreamController<SyncStatusInfo>.broadcast();

  Stream<SyncStatusInfo> get statusStream => _statusController.stream;
  SyncStatusInfo get currentStatus => _currentStatus;

  void _emitStatus(SyncStatusInfo info) {
    _currentStatus = info;
    _statusController.add(info);
  }

  SyncEngine({
    ExpenseRepository? repo,
    ImgbbService? imgbb,
    FirestoreService? firestore,
    Connectivity? connectivity,
  })  : _repo = repo ?? ExpenseRepository(),
        _imgbb = imgbb ?? ImgbbService(),
        _firestore = firestore ?? FirestoreService(),
        _connectivity = connectivity ?? Connectivity();

  bool get isSyncing => _isSyncing;

  /// Main sync execution flow (Parts 4.4, 4.5 & Tasks T3, T4).
  Future<void> syncNow({
    required AppUser? user,
    required AppSettings settings,
    bool isManual = false,
    void Function(int timestamp)? onSyncSuccess,
  }) async {
    if (_isSyncing) {
      debugPrint('SyncEngine: Already syncing, skipped concurrent trigger.');
      return;
    }

    if (user == null) {
      debugPrint('SyncEngine: No user logged in, skipping sync.');
      return;
    }

    // Check network connectivity
    List<ConnectivityResult> connectivityResults;
    try {
      connectivityResults = await _connectivity.checkConnectivity();
    } catch (_) {
      connectivityResults = [ConnectivityResult.none];
    }

    final isOffline = connectivityResults.isEmpty || connectivityResults.contains(ConnectivityResult.none);
    if (isOffline) {
      debugPrint('SyncEngine: Device is offline, skipping sync.');
      return;
    }

    final isWifi = connectivityResults.contains(ConnectivityResult.wifi);
    final isMobile = connectivityResults.contains(ConnectivityResult.mobile);

    // Respect Wi-Fi / Mobile data toggles for automatic sync (Task T4)
    if (!isManual) {
      if (isWifi && !settings.syncOverWifi) {
        debugPrint('SyncEngine: Wi-Fi connected but syncOverWifi is OFF, skipping automatic sync.');
        return;
      }
      if (isMobile && !settings.syncOverMobileData) {
        debugPrint('SyncEngine: Mobile data connected but syncOverMobileData is OFF, skipping automatic sync.');
        return;
      }
      if (!isWifi && !isMobile && !settings.syncOverWifi) {
        return;
      }
    }

    _isSyncing = true;
    _emitStatus(const SyncStatusInfo(
      state: SyncEngineState.syncing,
      lastMessage: 'Đang chuẩn bị đồng bộ...',
    ));

    try {
      // 1. Reset any records stuck in 'syncing' from app crash (Part 4.4)
      await _repo.resetStuckSyncing();

      // Ensure Phase C migration has run for current user (G9)
      await _repo.migrateToPhaseC(user.uid, displayName: user.displayName);

      // Ensure parent ledger document exists on Firestore before writing expenses (R2)
      final personalLedger = Ledger.personal(
        uid: user.uid,
        displayName: user.displayName ?? 'Tôi',
      );
      try {
        await _firestore.ensureLedgerExists(personalLedger);
      } catch (e) {
        debugPrint('SyncEngine ensure personal ledger error: $e');
      }

      try {
        final db = await LocalDb.database;
        final ledgerRows = await db.query(LocalDb.tableLedgers);
        final ownedLedgers = ledgerRows
            .map((r) => Ledger.fromMap(r))
            .where((l) => l.isOwner(user.uid) && l.isShared)
            .toList();
        for (final ledger in ownedLedgers) {
          try {
            await _firestore.ensureLedgerExists(ledger);
          } catch (e) {
            debugPrint('SyncEngine ensure shared ledger ${ledger.id} error: $e');
          }
        }
      } catch (e) {
        debugPrint('SyncEngine ensure owned ledgers error: $e');
      }

      // 2. First login on new device: restore from cloud if local DB is empty (Part 3.7)
      final localTotal = await _repo.getTotalCount(uid: user.uid);
      if (localTotal == 0) {
        _emitStatus(const SyncStatusInfo(
          state: SyncEngineState.syncing,
          lastMessage: 'Đang khôi phục dữ liệu từ đám mây...',
        ));
        try {
          final cloudRecords = await _firestore.fetchExpensesForRestore(user.uid, limit: 100);
          for (final exp in cloudRecords) {
            await _repo.insert(exp.copyWith(ownerUid: user.uid));
          }
        } catch (e) {
          debugPrint('SyncEngine restore error: $e');
        }
      }

      // 3. Process pending sync queue in batches of max 5 sequentially (Part 4.5 & Task T3)
      final pendingExpenses = await _repo.getPendingSyncExpenses(uid: user.uid, limit: 5);
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;

      for (final exp in pendingExpenses) {
        // Check backoff rule for failed records (only during auto sync)
        if (!isManual && exp.retryCount > 0) {
          if (exp.retryCount >= 5) {
            // Stays failed until manual retry
            continue;
          }
          final backoffRequired = _getBackoffMs(exp.retryCount);
          if ((now - exp.updatedAt) < backoffRequired) {
            // Not yet time to retry
            continue;
          }
        }

        // Mark as syncing
        await _repo.markSyncing(exp.id);

        try {
          if (!exp.deleted) {
            String? imageUrl = exp.imageUrl;
            String? imageDeleteUrl = exp.imageDeleteUrl;
            String? thumbUrl = exp.thumbUrl;

            // Step 1: Upload image to imgBB if not yet uploaded and local file exists
            if ((imageUrl == null || imageUrl.isEmpty) && exp.localImagePath != null) {
              final imageFile = File(exp.localImagePath!);
              if (imageFile.existsSync()) {
                _emitStatus(SyncStatusInfo(
                  state: SyncEngineState.syncing,
                  lastMessage: 'Đang tải ảnh "${exp.title}" lên imgBB...',
                ));

                try {
                  final uploadResult = await _imgbb.uploadImage(imageFile);
                  imageUrl = uploadResult.url;
                  imageDeleteUrl = uploadResult.deleteUrl;
                  thumbUrl = uploadResult.thumbUrl;

                  // Save image URLs immediately so crash does not cause re-upload (Part 4.5)
                  await _repo.markSynced(
                    exp.id,
                    imageUrl: imageUrl,
                    imageDeleteUrl: imageDeleteUrl,
                    thumbUrl: thumbUrl,
                  );
                } catch (imgError) {
                  final errStr = imgError.toString();
                  if (errStr.contains('SocketException') || errStr.contains('TimeoutException')) {
                    await _repo.update(exp.copyWith(syncStatus: 'pending'));
                    break; // Stop batch on network loss
                  } else {
                    await _repo.markFailed(exp.id, errStr);
                    _emitStatus(SyncStatusInfo(
                      state: SyncEngineState.error,
                      lastMessage: 'Lỗi tải ảnh: $errStr',
                      lastError: errStr,
                    ));
                    continue;
                  }
                }
              }
            }

            // Step 2: Write to Firestore at ledgers/{ledgerId}/expenses/{id} (G6, G7)
            _emitStatus(SyncStatusInfo(
              state: SyncEngineState.syncing,
              lastMessage: 'Đang lưu "${exp.title}" lên Firestore...',
            ));

            final effectiveLedgerId = exp.ledgerId ?? 'personal_${user.uid}';
            final toSave = exp.copyWith(
              ownerUid: user.uid,
              ledgerId: effectiveLedgerId,
              createdBy: exp.createdBy ?? user.uid,
              createdByName: exp.createdByName ?? user.displayName ?? 'Tôi',
              imageUrl: imageUrl,
              imageDeleteUrl: imageDeleteUrl,
              thumbUrl: thumbUrl,
            );

            try {
              await _firestore.saveExpenseToLedger(effectiveLedgerId, toSave);
            } catch (writeErr) {
              final isPermissionDenied = writeErr.toString().contains('permission-denied') ||
                  (writeErr is SyncException && writeErr.code == 'permission-denied');
              if (isPermissionDenied) {
                final db = await LocalDb.database;
                final ledgerRows = await db.query(
                  LocalDb.tableLedgers,
                  where: 'id = ?',
                  whereArgs: [effectiveLedgerId],
                );
                Ledger? ledger;
                if (ledgerRows.isNotEmpty) {
                  ledger = Ledger.fromMap(ledgerRows.first);
                } else if (effectiveLedgerId == 'personal_${user.uid}') {
                  ledger = Ledger.personal(uid: user.uid, displayName: user.displayName ?? 'Tôi');
                }

                if (ledger != null && ledger.isOwner(user.uid)) {
                  debugPrint('Permission denied on expense write. Ensuring parent ledger ${ledger.id} exists and retrying write once...');
                  await _firestore.ensureLedgerExists(ledger);
                  await _firestore.saveExpenseToLedger(effectiveLedgerId, toSave);
                } else {
                  rethrow;
                }
              } else {
                rethrow;
              }
            }

            // Step 3: Mark synced locally
            await _repo.markSynced(
              exp.id,
              imageUrl: imageUrl,
              imageDeleteUrl: imageDeleteUrl,
              thumbUrl: thumbUrl,
            );
          } else {
            // Record marked for soft deletion: remove from Firestore & cleanup local files
            _emitStatus(SyncStatusInfo(
              state: SyncEngineState.syncing,
              lastMessage: 'Đang xóa "${exp.title}"...',
            ));

            final effectiveLedgerId = exp.ledgerId ?? 'personal_${user.uid}';
            try {
              await _firestore.deleteExpenseFromLedger(effectiveLedgerId, exp.id);
            } catch (delErr) {
              final isPermissionDenied = delErr.toString().contains('permission-denied') ||
                  (delErr is SyncException && delErr.code == 'permission-denied');
              if (isPermissionDenied) {
                final db = await LocalDb.database;
                final ledgerRows = await db.query(
                  LocalDb.tableLedgers,
                  where: 'id = ?',
                  whereArgs: [effectiveLedgerId],
                );
                Ledger? ledger;
                if (ledgerRows.isNotEmpty) {
                  ledger = Ledger.fromMap(ledgerRows.first);
                } else if (effectiveLedgerId == 'personal_${user.uid}') {
                  ledger = Ledger.personal(uid: user.uid, displayName: user.displayName ?? 'Tôi');
                }
                if (ledger != null && ledger.isOwner(user.uid)) {
                  await _firestore.ensureLedgerExists(ledger);
                  await _firestore.deleteExpenseFromLedger(effectiveLedgerId, exp.id);
                } else {
                  rethrow;
                }
              } else {
                rethrow;
              }
            }

            // Delete local files
            if (exp.localImagePath != null) {
              final file = File(exp.localImagePath!);
              if (file.existsSync()) file.deleteSync();
            }
            if (exp.localThumbPath != null) {
              final thumbFile = File(exp.localThumbPath!);
              if (thumbFile.existsSync()) thumbFile.deleteSync();
            }

            // Hard delete from local SQLite
            await _repo.hardDelete(exp.id);
          }
        } catch (itemError) {
          debugPrint('Sync item error for ${exp.id}: $itemError');
          final errStr = itemError.toString();
          if (errStr.contains('SocketException') || errStr.contains('TimeoutException')) {
            await _repo.update(exp.copyWith(syncStatus: 'pending'));
            break;
          } else {
            await _repo.markFailed(exp.id, errStr);
            _emitStatus(SyncStatusInfo(
              state: SyncEngineState.error,
              lastMessage: 'Lỗi: $errStr',
              lastError: errStr,
            ));
          }
        }
      }

      // 4. Offline reverse geocoding backfill (Part 3.6)
      try {
        final recordsWithoutAddress = await _repo.getExpensesWithoutAddress(uid: user.uid);
        for (final exp in recordsWithoutAddress) {
          if (exp.lat != null && exp.lng != null) {
            final address = await LocationService.reverseGeocode(exp.lat!, exp.lng!);
            if (address != null && address.isNotEmpty) {
              await _repo.updateAddress(exp.id, address);
              // Also update in Firestore if already synced
              if (exp.syncStatus == 'synced') {
                final ledId = exp.ledgerId ?? 'personal_${user.uid}';
                await _firestore.saveExpenseToLedger(ledId, exp.copyWith(address: address));
              }
            }
          }
        }
      } catch (geoError) {
        debugPrint('Geocode backfill error: $geoError');
      }

      // 5. Sync pending activity logs (G4)
      await _syncPendingActivityLogs();

      // 6. Catch-up query on resume/start: updatedAt > lastPulledAt (G7)
      await catchUpUserLedgers(user.uid);

      // 7. Update lastSyncAt timestamp
      final finishTime = DateTime.now().toUtc().millisecondsSinceEpoch;
      onSyncSuccess?.call(finishTime);

      final remainingPending = await _repo.getPendingSyncCount(uid: user.uid);
      _emitStatus(SyncStatusInfo(
        state: SyncEngineState.idle,
        pendingCount: remainingPending,
        lastMessage: 'Đồng bộ hoàn tất',
      ));
    } catch (e) {
      debugPrint('SyncEngine global error: $e');
      _emitStatus(SyncStatusInfo(
        state: SyncEngineState.error,
        lastMessage: 'Lỗi đồng bộ: $e',
        lastError: e.toString(),
      ));
    } finally {
      _isSyncing = false;
    }
  }

  /// Merges a cloud expense record into the local SQLite database according to G7 rules.
  Future<void> mergeCloudExpense(Expense incoming) async {
    final local = await _repo.getById(incoming.id);
    final outcome = MergeEngine.evaluate(local: local, incoming: incoming);

    switch (outcome) {
      case MergeOutcome.applyIncoming:
        if (local == null) {
          await _repo.insert(incoming.copyWith(syncStatus: 'synced'));
        } else {
          // Keep local image paths if cloud record does not have local filesystem paths
          final merged = incoming.copyWith(
            localImagePath: local.localImagePath,
            localThumbPath: local.localThumbPath,
            syncStatus: 'synced',
          );
          final db = await LocalDb.database;
          await db.update(
            LocalDb.tableExpenses,
            merged.toMap(),
            where: 'id = ?',
            whereArgs: [merged.id],
          );
          ExpenseRepository.notifyChanged();
        }
        break;
      case MergeOutcome.deleteLocal:
        await _repo.softDelete(incoming.id);
        break;
      case MergeOutcome.keepLocal:
        // Local is authoritative or newer; keep local state pending to sync back
        break;
    }
  }

  /// Catch-up query on resume & start: queries Firestore expenses with updatedAt > lastPulledAt (G7).
  Future<void> catchUpUserLedgers(String uid) async {
    try {
      final db = await LocalDb.database;
      final rows = await db.query(LocalDb.tableLedgers);
      final ledgers = rows.map((r) => Ledger.fromMap(r)).toList();
      final userLedgers = ledgers.where((l) => l.isMember(uid) || l.isOwner(uid)).toList();

      for (final ledger in userLedgers) {
        final lastPulledAt = ledger.lastPulledAt?.millisecondsSinceEpoch ?? 0;
        final cloudExpenses = await _firestore.catchUpExpenses(ledger.id, lastPulledAt);
        for (final exp in cloudExpenses) {
          await mergeCloudExpense(exp);
        }

        final now = DateTime.now().toUtc().millisecondsSinceEpoch;
        await db.update(
          LocalDb.tableLedgers,
          {'lastPulledAt': now},
          where: 'id = ?',
          whereArgs: [ledger.id],
        );
      }
    } catch (e) {
      debugPrint('SyncEngine catchUpUserLedgers error: $e');
    }
  }

  /// Pushes un-synced activity logs from SQLite to Firestore (G4).
  Future<void> _syncPendingActivityLogs() async {
    try {
      final db = await LocalDb.database;
      final rows = await db.query(
        LocalDb.tableActivityLogs,
        orderBy: 'createdAt ASC',
        limit: 30,
      );
      for (final row in rows) {
        final log = ActivityLog.fromMap(row);
        await _firestore.saveActivityLog(log);
      }
    } catch (e) {
      debugPrint('SyncEngine _syncPendingActivityLogs error: $e');
    }
  }

  StreamSubscription<List<Expense>>? _foregroundSubscription;
  String? _listeningLedgerId;

  /// Starts listening to realtime Firestore snapshot stream for active ledger while in foreground (G7).
  void startForegroundListener(String ledgerId) {
    if (_listeningLedgerId == ledgerId && _foregroundSubscription != null) {
      return;
    }
    stopForegroundListener();
    _listeningLedgerId = ledgerId;
    _foregroundSubscription = _firestore.watchLedgerExpenses(ledgerId).listen(
      (expenses) {
        for (final exp in expenses) {
          mergeCloudExpense(exp);
        }
      },
      onError: (e) {
        debugPrint('SyncEngine foreground snapshot error on $ledgerId: $e');
      },
    );
  }

  /// Stops realtime foreground snapshot listener.
  void stopForegroundListener() {
    _foregroundSubscription?.cancel();
    _foregroundSubscription = null;
    _listeningLedgerId = null;
  }

  void dispose() {
    stopForegroundListener();
    _statusController.close();
  }

  /// Calculates backoff in milliseconds: 1m, 5m, 15m, 60m (Part 4.5).
  int _getBackoffMs(int retryCount) {
    switch (retryCount) {
      case 1:
        return 1 * 60 * 1000; // 1 min
      case 2:
        return 5 * 60 * 1000; // 5 min
      case 3:
        return 15 * 60 * 1000; // 15 min
      case 4:
      default:
        return 60 * 60 * 1000; // 60 min
    }
  }
}

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final repo = ref.watch(expenseRepositoryProvider);
  return SyncEngine(repo: repo);
});

final syncStatusProvider = StreamProvider<SyncStatusInfo>((ref) {
  final engine = ref.watch(syncEngineProvider);
  return engine.statusStream;
});
