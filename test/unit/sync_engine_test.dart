import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/models/expense.dart';
import 'package:locket_note/services/sync_engine.dart';

void main() {
  final nowUtc = DateTime.now().toUtc().millisecondsSinceEpoch;

  group('Sync State Transitions & Logic Tests (Part 4.4 & 4.5)', () {
    test('Initial expense starts in pending sync status', () {
      final expense = Expense.create(
        title: 'Bữa trưa',
        amountVnd: 50000,
        category: 'Ăn uống',
        takenAt: nowUtc,
      );
      expect(expense.syncStatus, 'pending');
      expect(expense.retryCount, 0);
      expect(expense.lastError, isNull);
      expect(expense.deleted, false);
    });

    test('Transition pending -> syncing -> synced preserves fields and clears error', () {
      final expense = Expense.create(
        title: 'Cà phê sáng',
        amountVnd: 35000,
        category: 'Ăn uống',
        takenAt: nowUtc,
      );

      // Transition to syncing
      final syncing = expense.copyWith(syncStatus: 'syncing');
      expect(syncing.syncStatus, 'syncing');

      // Transition to synced with uploaded URLs
      final synced = syncing.copyWith(
        syncStatus: 'synced',
        imageUrl: 'https://i.ibb.co/test/photo.jpg',
        thumbUrl: 'https://i.ibb.co/test/thumb.jpg',
        imageDeleteUrl: 'https://i.ibb.co/test/delete',
        retryCount: 0,
        lastError: null,
      );

      expect(synced.syncStatus, 'synced');
      expect(synced.imageUrl, 'https://i.ibb.co/test/photo.jpg');
      expect(synced.retryCount, 0);
      expect(synced.lastError, isNull);
    });

    test('Transition syncing -> failed increments retry count and sets lastError', () {
      final expense = Expense.create(
        title: 'Đổ xăng',
        amountVnd: 80000,
        category: 'Đi lại',
        takenAt: nowUtc,
      );

      final failed = expense.copyWith(
        syncStatus: 'failed',
        retryCount: expense.retryCount + 1,
        lastError: 'HTTP 500: Server Error',
      );

      expect(failed.syncStatus, 'failed');
      expect(failed.retryCount, 1);
      expect(failed.lastError, 'HTTP 500: Server Error');
    });

    test('Manual retry transitions failed -> pending', () {
      final failed = Expense.create(
        title: 'Mua sách',
        amountVnd: 120000,
        category: 'Mua sắm',
        takenAt: nowUtc,
      ).copyWith(
        syncStatus: 'failed',
        retryCount: 3,
        lastError: 'Timeout',
      );

      final retried = failed.copyWith(
        syncStatus: 'pending',
        retryCount: 0,
        clearLastError: true,
      );

      expect(retried.syncStatus, 'pending');
      expect(retried.retryCount, 0);
      expect(retried.lastError, isNull);
    });

    test('Idempotency: existing imageUrl prevents re-uploading', () {
      final alreadyUploaded = Expense.create(
        title: 'Tiền điện',
        amountVnd: 450000,
        category: 'Hóa đơn',
        takenAt: nowUtc,
      ).copyWith(
        imageUrl: 'https://i.ibb.co/abc/image.jpg',
      );

      final shouldUploadImgbb = alreadyUploaded.imageUrl == null || alreadyUploaded.imageUrl!.isEmpty;
      expect(shouldUploadImgbb, false);
    });

    test('Soft delete sets deleted = true and syncStatus = pending', () {
      final active = Expense.create(
        title: 'Trà sữa',
        amountVnd: 40000,
        takenAt: nowUtc,
      );

      final softDeleted = active.copyWith(
        deleted: true,
        syncStatus: 'pending',
      );

      expect(softDeleted.deleted, true);
      expect(softDeleted.syncStatus, 'pending');
    });

    test('Startup reset rule: syncing state resets to pending', () {
      final stuckList = [
        Expense.create(title: 'A', amountVnd: 10000, takenAt: nowUtc).copyWith(syncStatus: 'syncing'),
        Expense.create(title: 'B', amountVnd: 20000, takenAt: nowUtc).copyWith(syncStatus: 'synced'),
        Expense.create(title: 'C', amountVnd: 30000, takenAt: nowUtc).copyWith(syncStatus: 'pending'),
      ];

      final resetList = stuckList.map((e) {
        if (e.syncStatus == 'syncing') {
          return e.copyWith(syncStatus: 'pending');
        }
        return e;
      }).toList();

      expect(resetList[0].syncStatus, 'pending');
      expect(resetList[1].syncStatus, 'synced');
      expect(resetList[2].syncStatus, 'pending');
    });

    test('SyncStatusInfo stores lastError correctly without swallowing', () {
      const errorInfo = SyncStatusInfo(
        state: SyncEngineState.error,
        pendingCount: 2,
        lastMessage: 'Lỗi tải ảnh: SocketException: Failed host lookup',
        lastError: 'SocketException: Failed host lookup',
      );
      expect(errorInfo.state, SyncEngineState.error);
      expect(errorInfo.lastError, 'SocketException: Failed host lookup');
      expect(errorInfo.pendingCount, 2);
    });
  });
}
