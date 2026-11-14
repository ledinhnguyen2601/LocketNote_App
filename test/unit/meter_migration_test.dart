import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/local_db.dart';
import 'package:locket_note/models/meter.dart';
import 'package:locket_note/models/meter_reading.dart';
import 'package:sqflite/sqflite.dart';

class FakeMeterMigrationDatabase implements Database {
  final List<String> executedStatements = [];
  final Map<String, List<Map<String, dynamic>>> tables = {};

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    executedStatements.add(sql);
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) async {
    executedStatements.add(sql);
    return [];
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    return tables[table] ?? [];
  }

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    tables[table] ??= [];
    tables[table]!.add(Map<String, dynamic>.from(values));
    return 1;
  }

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) async => 1;

  @override
  Future<int> delete(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) async => 1;

  @override
  Future<T> transaction<T>(Future<T> Function(Transaction txn) action, {bool? exclusive}) async {
    throw UnimplementedError();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('SQLite Schema v4 Migration & Model Tests (SPEC_METER M2)', () {
    test('LocalDb.upgradeToV4 creates meters and meter_readings tables and indexes', () async {
      final fakeDb = FakeMeterMigrationDatabase();
      await LocalDb.upgradeToV4(fakeDb);

      // Verify meters table DDL
      final hasMetersTable = fakeDb.executedStatements.any(
        (s) => s.contains('CREATE TABLE IF NOT EXISTS meters'),
      );
      expect(hasMetersTable, isTrue);

      // Verify meters indexes
      expect(fakeDb.executedStatements.any((s) => s.contains('idx_meters_ledgerId')), isTrue);
      expect(fakeDb.executedStatements.any((s) => s.contains('idx_meters_deleted')), isTrue);
      expect(fakeDb.executedStatements.any((s) => s.contains('idx_meters_syncStatus')), isTrue);

      // Verify meter_readings table DDL
      final hasReadingsTable = fakeDb.executedStatements.any(
        (s) => s.contains('CREATE TABLE IF NOT EXISTS meter_readings'),
      );
      expect(hasReadingsTable, isTrue);

      // Verify meter_readings indexes
      expect(fakeDb.executedStatements.any((s) => s.contains('idx_meter_readings_meterId')), isTrue);
      expect(fakeDb.executedStatements.any((s) => s.contains('idx_meter_readings_meterId_takenAt')), isTrue);
      expect(fakeDb.executedStatements.any((s) => s.contains('idx_meter_readings_ledgerId')), isTrue);
      expect(fakeDb.executedStatements.any((s) => s.contains('idx_meter_readings_syncStatus')), isTrue);
      expect(fakeDb.executedStatements.any((s) => s.contains('idx_meter_readings_deleted')), isTrue);
    });

    test('Meter model serializes and deserializes SQLite and Firestore maps accurately', () {
      final meter = Meter.create(
        ledgerId: 'personal_user123',
        name: 'Điện phòng 3',
        kind: 'electric',
        unitPrice: 3500,
        fixedFee: 10000,
        counterDigits: 5,
        hasRedDecimalDigit: true,
        reminderDay: 30,
        reminderTime: '20:00',
        createdBy: 'user123',
      );

      final map = meter.toMap();
      expect(map['name'], equals('Điện phòng 3'));
      expect(map['unitPrice'], equals(3500));
      expect(map['hasRedDecimalDigit'], equals(1));

      final restored = Meter.fromMap(map);
      expect(restored.id, equals(meter.id));
      expect(restored.name, equals('Điện phòng 3'));
      expect(restored.unitPrice, equals(3500));
      expect(restored.fixedFee, equals(10000));
      expect(restored.counterDigits, equals(5));
      expect(restored.hasRedDecimalDigit, isTrue);
      expect(restored.reminderDay, equals(30));
      expect(restored.reminderTime, equals('20:00'));

      final firestoreMap = meter.toFirestoreMap();
      expect(firestoreMap['hasRedDecimalDigit'], isTrue);
      final fromFs = Meter.fromFirestoreMap(firestoreMap);
      expect(fromFs.name, equals(meter.name));
      expect(fromFs.unitPrice, equals(meter.unitPrice));
    });

    test('MeterReading model serializes and deserializes SQLite and Firestore maps accurately', () {
      final reading = MeterReading.create(
        meterId: 'meter_1',
        ledgerId: 'personal_user123',
        valueTenths: 27710, // 2771.0
        photoLocalPath: '/path/to/photo.jpg',
        thumbPath: '/path/to/thumb.jpg',
        consumptionTenths: 1567, // 156.7
        amountVnd: 548450,
        createdBy: 'user123',
      );

      expect(reading.displayValue, equals('2771.0'));
      expect(reading.displayConsumption, equals('156.7'));

      final map = reading.toMap();
      expect(map['valueTenths'], equals(27710));
      expect(map['amountVnd'], equals(548450));
      expect(map['consumptionTenths'], equals(1567));

      final restored = MeterReading.fromMap(map);
      expect(restored.id, equals(reading.id));
      expect(restored.valueTenths, equals(27710));
      expect(restored.amountVnd, equals(548450));
      expect(restored.consumptionTenths, equals(1567));
      expect(restored.isBaseline, isFalse);

      final fsMap = reading.toFirestoreMap();
      final fromFs = MeterReading.fromFirestoreMap(fsMap);
      expect(fromFs.id, equals(reading.id));
      expect(fromFs.amountVnd, equals(548450));
    });
  });
}
