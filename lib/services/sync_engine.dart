import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/expense_repository.dart';
import '../models/app_settings.dart';
import 'auth_service.dart';
import 'firestore_service.dart';
import 'imgbb_service.dart';
import 'location_service.dart';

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

            // Step 2: Write to Firestore at locketnote_users/{uid}/expenses/{id}
            _emitStatus(SyncStatusInfo(
              state: SyncEngineState.syncing,
              lastMessage: 'Đang lưu "${exp.title}" lên Firestore...',
            ));

            final toSave = exp.copyWith(
              ownerUid: user.uid,
              imageUrl: imageUrl,
              imageDeleteUrl: imageDeleteUrl,
              thumbUrl: thumbUrl,
            );

            await _firestore.saveExpense(user.uid, toSave);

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

            await _firestore.deleteExpense(user.uid, exp.id);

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
                await _firestore.saveExpense(user.uid, exp.copyWith(address: address));
              }
            }
          }
        }
      } catch (geoError) {
        debugPrint('Geocode backfill error: $geoError');
      }

      // 5. Update lastSyncAt timestamp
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
