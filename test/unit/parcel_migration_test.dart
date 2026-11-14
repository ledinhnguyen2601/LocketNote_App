import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/data/local_db.dart';
import 'package:locket_note/models/parcel_order.dart';
import 'package:sqflite/sqflite.dart';

class FakeParcelMigrationDatabase implements Database {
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
  }) async =>
      1;

  @override
  Future<int> delete(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    tables[table]?.clear();
    return 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('SQLite Schema v5 Migration & Parcel Models (SPEC_PARCEL P2, P7)', () {
    test('LocalDb database version is 5', () {
      expect(LocalDb.dbVersion, equals(5));
      expect(LocalDb.tableParcelOrders, equals('parcel_orders'));
    });

    test('LocalDb.upgradeToV5 creates parcel_orders table and indexes', () async {
      final fakeDb = FakeParcelMigrationDatabase();
      await LocalDb.upgradeToV5(fakeDb);

      // Verify parcel_orders table DDL
      final hasParcelTable = fakeDb.executedStatements.any(
        (s) => s.contains('CREATE TABLE IF NOT EXISTS parcel_orders'),
      );
      expect(hasParcelTable, isTrue);

      // Verify required columns in table creation
      final tableStatement = fakeDb.executedStatements.firstWhere(
        (s) => s.contains('CREATE TABLE IF NOT EXISTS parcel_orders'),
      );
      expect(tableStatement, contains('id TEXT PRIMARY KEY'));
      expect(tableStatement, contains('trackingCode TEXT NOT NULL'));
      expect(tableStatement, contains('carrier TEXT NOT NULL'));
      expect(tableStatement, contains('amountToPay INTEGER NOT NULL DEFAULT 0'));
      expect(tableStatement, contains('paymentType TEXT NOT NULL DEFAULT \'prepaid\''));
      expect(tableStatement, contains('status TEXT NOT NULL DEFAULT \'pending\''));
      expect(tableStatement, contains('checkedAt INTEGER'));
      expect(tableStatement, contains('parcelPhotoPath TEXT'));
      expect(tableStatement, contains('resultsJson TEXT'));

      // Verify indexes
      expect(fakeDb.executedStatements.any((s) => s.contains('idx_parcel_orders_status')), isTrue);
      expect(fakeDb.executedStatements.any((s) => s.contains('idx_parcel_orders_trackingCode')), isTrue);
      expect(fakeDb.executedStatements.any((s) => s.contains('idx_parcel_orders_createdAt')), isTrue);
    });

    test('ParcelOrder model serialization and copyWith tests', () {
      final order = ParcelOrder.create(
        trackingCode: 'SPXVN04123456789',
        carrier: 'Shopee Express',
        shopName: 'Official Store',
        recipientName: 'Nguyen Van Anh',
        recipientPhone: '0987654321',
        recipientAddress: '123 Nguyen Trai',
        amountToPay: 0,
        paymentType: 'prepaid',
        orderId: 'ORD-123',
        productNames: 'Ao thun',
      );

      expect(order.isPending, isTrue);
      expect(order.isChecked, isFalse);
      expect(order.isPrepaid, isTrue);
      expect(order.isCod, isFalse);

      final map = order.toMap();
      final restored = ParcelOrder.fromMap(map);

      expect(restored.id, equals(order.id));
      expect(restored.trackingCode, equals(order.trackingCode));
      expect(restored.carrier, equals(order.carrier));
      expect(restored.shopName, equals(order.shopName));
      expect(restored.amountToPay, equals(0));
      expect(restored.paymentType, equals('prepaid'));

      final checked = order.copyWith(
        status: 'checked',
        checkedAt: 1700000000000,
        parcelPhotoPath: '/data/parcels/proof.jpg',
        resultsJson: '[]',
      );

      expect(checked.isChecked, isTrue);
      expect(checked.isPending, isFalse);
      expect(checked.parcelPhotoPath, equals('/data/parcels/proof.jpg'));
    });
  });
}
