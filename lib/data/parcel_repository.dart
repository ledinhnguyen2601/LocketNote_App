import 'dart:async';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:locket_note/data/local_db.dart';
import 'package:locket_note/models/parcel_order.dart';
import 'package:locket_note/utils/pii_masker.dart';

/// Local repository for parcel orders (Phase E).
/// All operations are 100% offline and local (P2 compliance: zero cloud upload).
class ParcelRepository {
  final Future<Database> Function() _getDb;

  static final StreamController<void> _changeController = StreamController<void>.broadcast();
  static Stream<void> get changes => _changeController.stream;
  static void notifyChanges() {
    if (!_changeController.isClosed) {
      _changeController.add(null);
    }
  }

  ParcelRepository({Future<Database> Function()? dbProvider})
      : _getDb = dbProvider ?? (() => LocalDb.database);

  /// Retrieves all pending orders ("Đang chờ") ordered by newest first.
  Future<List<ParcelOrder>> getPendingOrders() async {
    final db = await _getDb();
    final rows = await db.query(
      LocalDb.tableParcelOrders,
      where: 'status = ?',
      whereArgs: ['pending'],
      orderBy: 'createdAt DESC',
    );
    return rows.map((r) => ParcelOrder.fromMap(r)).toList();
  }

  /// Retrieves all checked orders ("Đã check") ordered by check timestamp descending.
  Future<List<ParcelOrder>> getCheckedOrders() async {
    final db = await _getDb();
    final rows = await db.query(
      LocalDb.tableParcelOrders,
      where: 'status = ?',
      whereArgs: ['checked'],
      orderBy: 'checkedAt DESC, updatedAt DESC',
    );
    return rows.map((r) => ParcelOrder.fromMap(r)).toList();
  }

  /// Returns the count of pending orders for badge display on TodayScreen tile.
  Future<int> getPendingOrdersCount() async {
    final db = await _getDb();
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM ${LocalDb.tableParcelOrders} WHERE status = ?',
      ['pending'],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Retrieves a single parcel order by its ID.
  Future<ParcelOrder?> getOrderById(String id) async {
    final db = await _getDb();
    final rows = await db.query(
      LocalDb.tableParcelOrders,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ParcelOrder.fromMap(rows.first);
  }

  /// Inserts a new expected parcel order.
  Future<void> insertOrder(ParcelOrder order) async {
    final db = await _getDb();
    await db.insert(
      LocalDb.tableParcelOrders,
      order.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyChanges();
    PiiMasker.log('Inserted parcel order: ${order.trackingCode} (status: ${order.status})');
  }

  /// Updates an existing parcel order.
  Future<void> updateOrder(ParcelOrder order) async {
    final db = await _getDb();
    await db.update(
      LocalDb.tableParcelOrders,
      order.toMap(),
      where: 'id = ?',
      whereArgs: [order.id],
    );
    notifyChanges();
    PiiMasker.log('Updated parcel order: ${order.id} (tracking: ${order.trackingCode})');
  }

  /// Marks an order as verified ("Đã check"), storing check timestamp, parcel photo path,
  /// and the per-field verification results JSON as proof (P7).
  Future<void> markAsChecked(
    String id, {
    required String parcelPhotoPath,
    required String resultsJson,
  }) async {
    final db = await _getDb();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.update(
      LocalDb.tableParcelOrders,
      {
        'status': 'checked',
        'checkedAt': now,
        'parcelPhotoPath': parcelPhotoPath,
        'resultsJson': resultsJson,
        'updatedAt': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyChanges();
    PiiMasker.log('Marked parcel order checked: $id');
  }

  /// Deletes a single parcel order.
  Future<void> deleteOrder(String id) async {
    final db = await _getDb();
    await db.delete(
      LocalDb.tableParcelOrders,
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyChanges();
    PiiMasker.log('Deleted parcel order: $id');
  }

  /// Completely wipes all parcel orders and deletes locally stored parcel photos (P2: Data Wipe).
  Future<void> wipeAllParcelData() async {
    final db = await _getDb();
    await db.delete(LocalDb.tableParcelOrders);

    // Delete cached local parcel images
    try {
      final docDir = await getApplicationDocumentsDirectory();
      final parcelDir = Directory('${docDir.path}/parcels');
      if (await parcelDir.exists()) {
        await parcelDir.delete(recursive: true);
        PiiMasker.log('Deleted local parcels photo directory');
      }
    } catch (e) {
      PiiMasker.log('Error deleting local parcel photos: $e');
    }

    notifyChanges();
    PiiMasker.log('Successfully wiped all parcel data');
  }
}
