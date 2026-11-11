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

  const SyncStatusInfo({
    this.state = SyncEngineState.idle,
    this.pendingCount = 0,
    this.lastMessage,
  });
}

class SyncEngine {
  final ExpenseRepository _repo;
  final ImgbbService _imgbb;
  final FirestoreService _firestore;
  final Connectivity _connectivity;

  bool _isSyncing = false;
  final StreamController<SyncStatusInfo> _statusController = StreamController<SyncStatusInfo>.broadcast();

  Stream<SyncStatusInfo> get statusStream => _statusController.stream;

  SyncEngine({
    ExpenseRepository? repo,
    ImgbbService? imgbb,
    FirestoreService? firestore,
    Connectivity? connectivity,
  })  : _repo = repo ?? ExpenseRepository(),
        _imgbb = imgbb ?? ImgbbService(),
        _firestore = firestore ?? FirestoreService(),
        _connectivity = connectivity ?? Connectivity();

  /// Calculates backoff required duration in ms based on retryCount (Part 4.5).
  int _getBackoffMs(int retryCount) {
    switch (retryCount) {
      case 1:
        return 1 * 60 * 1000; // 1 min
      case 2:
        return 5 * 60 * 1000; // 5 mins
      case 3:
        return 15 * 60 * 1000; // 15 mins
      case 4:
        return 60 * 60 * 1000; // 60 mins
      default:
        return 24 * 60 * 60 * 1000; // 24 hours (manual retry required after 5)
    }
  }

  /// Triggers a synchronization run (Part 4.4 & 4.5).
  /// [isManual] is true when triggered by "Đồng bộ ngay" or "Thử lại".
  Future<void> syncNow({
    required AppUser? user,
    required AppSettings settings,
    Function(int timestampUtcMs)? onSyncSuccess,
    bool isManual = false,
  }) async {
    if (_isSyncing) {
      debugPrint('SyncEngine: Sync already in progress, skipping.');
      return;
    }

    // Must be logged in to sync with cloud
    if (user == null) {
      debugPrint('SyncEngine: User unauthenticated, skipping cloud sync.');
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

    // Respect "Chỉ đồng bộ khi dùng Wi-Fi" setting
    if (settings.wifiOnlySync && !connectivityResults.contains(ConnectivityResult.wifi)) {
      debugPrint('SyncEngine: Mobile network detected and wifiOnlySync is true, skipping sync.');
      return;
    }

    _isSyncing = true;
    _statusController.add(const SyncStatusInfo(state: SyncEngineState.syncing, lastMessage: 'Đang chuẩn bị đồng bộ...'));

    try {
      // 1. Reset any records stuck in 'syncing' from app crash (Part 4.4)
      await _repo.resetStuckSyncing();

      // 2. First login on new device: restore from cloud if local DB is empty (Part 3.7)
      final localTotal = await _repo.getTotalCount();
      if (localTotal == 0) {
        _statusController.add(const SyncStatusInfo(state: SyncEngineState.syncing, lastMessage: 'Đang khôi phục dữ liệu từ đám mây...'));
        try {
          final cloudRecords = await _firestore.fetchExpensesForRestore(user.uid, limit: 100);
          for (final exp in cloudRecords) {
            await _repo.insert(exp);
          }
        } catch (e) {
          debugPrint('SyncEngine restore error: $e');
        }
      }

      // 3. Process pending sync queue in batches of max 5 sequentially (Part 4.5)
      final pendingExpenses = await _repo.getPendingSyncExpenses(limit: 5);
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;

      for (final exp in pendingExpenses) {
        // Check backoff rule for failed records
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
                _statusController.add(SyncStatusInfo(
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
                  // Distinguish network connection loss from real errors
                  final errStr = imgError.toString();
                  if (errStr.contains('SocketException') || errStr.contains('TimeoutException')) {
                    // Revert to pending without incrementing retry count
                    await _repo.update(exp.copyWith(syncStatus: 'pending'));
                    break; // Stop batch on network loss
                  } else {
                    await _repo.markFailed(exp.id, errStr);
                    continue;
                  }
                }
              }
            }

            // Step 2: Write to Firestore at locketnote_users/{uid}/expenses/{id}
            _statusController.add(SyncStatusInfo(
              state: SyncEngineState.syncing,
              lastMessage: 'Đang lưu "${exp.title}" lên Firestore...',
            ));

            final toSave = exp.copyWith(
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
            _statusController.add(SyncStatusInfo(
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
          }
        }
      }

      // 4. Offline reverse geocoding backfill (Part 3.6)
      try {
        final recordsWithoutAddress = await _repo.getExpensesWithoutAddress();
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

      final remainingPending = await _repo.getPendingSyncCount();
      _statusController.add(SyncStatusInfo(
        state: SyncEngineState.idle,
        pendingCount: remainingPending,
        lastMessage: 'Đồng bộ hoàn tất',
      ));
    } catch (globalError) {
      debugPrint('SyncEngine global error: $globalError');
      final remainingPending = await _repo.getPendingSyncCount();
      _statusController.add(SyncStatusInfo(
        state: SyncEngineState.error,
        pendingCount: remainingPending,
        lastMessage: 'Lỗi: $globalError',
      ));
    } finally {
      _isSyncing = false;
    }
  }

  void dispose() {
    _statusController.close();
  }
}

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final engine = SyncEngine();
  ref.onDispose(engine.dispose);
  return engine;
});
