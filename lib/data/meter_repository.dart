import 'dart:async';
import 'package:sqflite/sqflite.dart';
import '../models/meter.dart';
import '../models/meter_reading.dart';
import 'local_db.dart';

class MeterRepository {
  final String? _defaultUid;
  final String? _activeLedgerId;
  final Database? mockDb;

  static final StreamController<void> _changesController = StreamController<void>.broadcast();

  /// Global broadcast stream emitting on every write operation.
  static Stream<void> get changes => _changesController.stream;

  /// Emits a repository write notification so that reactive UI providers update immediately.
  static void notifyChanged() {
    if (!_changesController.isClosed) {
      _changesController.add(null);
    }
  }

  MeterRepository({String? uid, String? ledgerId, this.mockDb})
      : _defaultUid = uid,
        _activeLedgerId = ledgerId;

  Future<Database> get _db async => mockDb ?? await LocalDb.database;

  String? get effectiveLedgerId {
    if (_activeLedgerId != null && _activeLedgerId.isNotEmpty) {
      return _activeLedgerId;
    }
    if (_defaultUid != null && _defaultUid.isNotEmpty) {
      return 'personal_$_defaultUid';
    }
    return null;
  }

  /// Retrieves all non-deleted meters for the current active ledger.
  Future<List<Meter>> getMeters() async {
    final db = await _db;
    final ledgerId = effectiveLedgerId;
    if (ledgerId == null) return [];

    final rows = await db.query(
      LocalDb.tableMeters,
      where: 'ledgerId = ? AND deleted = 0',
      whereArgs: [ledgerId],
      orderBy: 'createdAt DESC',
    );

    return rows.map((r) => Meter.fromMap(r)).toList();
  }

  /// Retrieves a specific meter by ID.
  Future<Meter?> getMeterById(String id) async {
    final db = await _db;
    final rows = await db.query(
      LocalDb.tableMeters,
      where: 'id = ? AND deleted = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Meter.fromMap(rows.first);
  }

  /// Inserts a new meter.
  Future<void> insertMeter(Meter meter) async {
    final db = await _db;
    await db.insert(
      LocalDb.tableMeters,
      meter.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyChanged();
  }

  /// Updates an existing meter.
  Future<void> updateMeter(Meter meter) async {
    final db = await _db;
    await db.update(
      LocalDb.tableMeters,
      meter.toMap(),
      where: 'id = ?',
      whereArgs: [meter.id],
    );
    notifyChanged();
  }

  /// Soft deletes a meter.
  Future<void> softDeleteMeter(String id) async {
    final db = await _db;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.update(
      LocalDb.tableMeters,
      {
        'deleted': 1,
        'updatedAt': now,
        'syncStatus': 'pending',
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyChanged();
  }

  /// Retrieves all non-deleted readings for a meter in reverse chronological order.
  Future<List<MeterReading>> getReadingsForMeter(String meterId) async {
    final db = await _db;
    final rows = await db.query(
      LocalDb.tableMeterReadings,
      where: 'meterId = ? AND deleted = 0',
      whereArgs: [meterId],
      orderBy: 'takenAt DESC',
    );
    return rows.map((r) => MeterReading.fromMap(r)).toList();
  }

  /// Retrieves a specific reading by ID.
  Future<MeterReading?> getReadingById(String id) async {
    final db = await _db;
    final rows = await db.query(
      LocalDb.tableMeterReadings,
      where: 'id = ? AND deleted = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MeterReading.fromMap(rows.first);
  }

  /// Retrieves the last confirmed reading prior to the specified timestamp (for M4 previous reading).
  Future<MeterReading?> getLastConfirmedReading(String meterId, {int? beforeTimestamp}) async {
    final db = await _db;
    final whereBuffer = StringBuffer('meterId = ? AND confirmed = 1 AND deleted = 0');
    final whereArgs = <dynamic>[meterId];

    if (beforeTimestamp != null) {
      whereBuffer.write(' AND takenAt < ?');
      whereArgs.add(beforeTimestamp);
    }

    final rows = await db.query(
      LocalDb.tableMeterReadings,
      where: whereBuffer.toString(),
      whereArgs: whereArgs,
      orderBy: 'takenAt DESC',
      limit: 1,
    );

    if (rows.isEmpty) return null;
    return MeterReading.fromMap(rows.first);
  }

  /// Retrieves the historical consumptions (in tenths) for up to [limit] recent billing periods.
  Future<List<int>> getHistoricalConsumptions(String meterId, {int limit = 3}) async {
    final db = await _db;
    final rows = await db.query(
      LocalDb.tableMeterReadings,
      columns: ['consumptionTenths'],
      where: 'meterId = ? AND confirmed = 1 AND deleted = 0 AND isBaseline = 0 AND consumptionTenths IS NOT NULL',
      whereArgs: [meterId],
      orderBy: 'takenAt DESC',
      limit: limit,
    );

    return rows
        .map((r) => (r['consumptionTenths'] as num?)?.toInt())
        .whereType<int>()
        .toList();
  }

  /// Inserts a new meter reading.
  Future<void> insertReading(MeterReading reading) async {
    if (reading.takenAt.isAfter(DateTime.now())) {
      throw ArgumentError('Không thể chọn thời điểm trong tương lai');
    }
    final db = await _db;
    await db.insert(
      LocalDb.tableMeterReadings,
      reading.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyChanged();
  }

  /// Updates an existing meter reading.
  Future<void> updateReading(MeterReading reading) async {
    if (reading.takenAt.isAfter(DateTime.now())) {
      throw ArgumentError('Không thể chọn thời điểm trong tương lai');
    }
    final db = await _db;
    await db.update(
      LocalDb.tableMeterReadings,
      reading.toMap(),
      where: 'id = ?',
      whereArgs: [reading.id],
    );
    notifyChanged();
  }

  /// Soft deletes a reading.
  Future<void> softDeleteReading(String id) async {
    final db = await _db;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.update(
      LocalDb.tableMeterReadings,
      {
        'deleted': 1,
        'updatedAt': now,
        'syncStatus': 'pending',
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyChanged();
  }
}
