import 'dart:convert';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class LocalDb {
  static const String _dbName = 'locket_note.db';
  static const int dbVersion = 5;

  static const String tableExpenses = 'expenses';
  static const String tableLedgers = 'ledgers';
  static const String tableActivityLogs = 'activity_logs';
  static const String tableMeters = 'meters';
  static const String tableMeterReadings = 'meter_readings';
  static const String tableParcelOrders = 'parcel_orders';

  static Database? _database;

  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  static Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    return await openDatabase(
      path,
      version: dbVersion,
      onCreate: (db, version) async {
        await _createTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE $tableExpenses ADD COLUMN ownerUid TEXT');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_expenses_ownerUid ON $tableExpenses(ownerUid)');
        }
        if (oldVersion < 3) {
          await upgradeToV3(db);
        }
        if (oldVersion < 4) {
          await upgradeToV4(db);
        }
        if (oldVersion < 5) {
          await upgradeToV5(db);
        }
      },
    );
  }

  static Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE $tableExpenses (
        id TEXT PRIMARY KEY,
        ownerUid TEXT,
        title TEXT NOT NULL,
        amountVnd INTEGER NOT NULL,
        category TEXT NOT NULL DEFAULT 'Khác',
        note TEXT,
        takenAt INTEGER NOT NULL,
        lat REAL,
        lng REAL,
        address TEXT,
        localImagePath TEXT,
        localThumbPath TEXT,
        imageUrl TEXT,
        imageDeleteUrl TEXT,
        thumbUrl TEXT,
        syncStatus TEXT NOT NULL DEFAULT 'pending',
        retryCount INTEGER NOT NULL DEFAULT 0,
        lastError TEXT,
        deleted INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL,
        ledgerId TEXT,
        createdBy TEXT,
        createdByName TEXT,
        updatedBy TEXT,
        deleteRequestByUid TEXT,
        deleteRequestByName TEXT,
        deleteRequestAt INTEGER
      )
    ''');

    await db.execute('CREATE INDEX idx_expenses_takenAt ON $tableExpenses(takenAt)');
    await db.execute('CREATE INDEX idx_expenses_syncStatus ON $tableExpenses(syncStatus)');
    await db.execute('CREATE INDEX idx_expenses_category ON $tableExpenses(category)');
    await db.execute('CREATE INDEX idx_expenses_ownerUid ON $tableExpenses(ownerUid)');
    await db.execute('CREATE INDEX idx_expenses_ledgerId ON $tableExpenses(ledgerId)');
    await db.execute('CREATE INDEX idx_expenses_createdBy ON $tableExpenses(createdBy)');

    await db.execute('''
      CREATE TABLE $tableLedgers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        ownerUid TEXT NOT NULL,
        type TEXT NOT NULL,
        memberUids TEXT NOT NULL,
        membersJson TEXT NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL,
        lastPulledAt INTEGER
      )
    ''');
    await db.execute('CREATE INDEX idx_ledgers_ownerUid ON $tableLedgers(ownerUid)');
    await db.execute('CREATE INDEX idx_ledgers_type ON $tableLedgers(type)');

    await db.execute('''
      CREATE TABLE $tableActivityLogs (
        id TEXT PRIMARY KEY,
        ledgerId TEXT NOT NULL,
        actorUid TEXT NOT NULL,
        actorName TEXT NOT NULL,
        action TEXT NOT NULL,
        expenseId TEXT,
        title TEXT,
        amountVnd INTEGER,
        beforeJson TEXT,
        afterJson TEXT,
        createdAt INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_activity_logs_ledgerId_createdAt ON $tableActivityLogs(ledgerId, createdAt DESC)');

    await db.execute('''
      CREATE TABLE $tableMeters (
        id TEXT PRIMARY KEY,
        ledgerId TEXT NOT NULL,
        name TEXT NOT NULL,
        kind TEXT NOT NULL,
        unitLabel TEXT NOT NULL,
        unitPrice INTEGER NOT NULL,
        fixedFee INTEGER NOT NULL DEFAULT 0,
        counterDigits INTEGER NOT NULL DEFAULT 5,
        hasRedDecimalDigit INTEGER NOT NULL DEFAULT 1,
        reminderDay INTEGER,
        reminderTime TEXT,
        createdBy TEXT NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL,
        deleted INTEGER NOT NULL DEFAULT 0,
        syncStatus TEXT NOT NULL DEFAULT 'pending'
      )
    ''');
    await db.execute('CREATE INDEX idx_meters_ledgerId ON $tableMeters(ledgerId)');
    await db.execute('CREATE INDEX idx_meters_deleted ON $tableMeters(deleted)');
    await db.execute('CREATE INDEX idx_meters_syncStatus ON $tableMeters(syncStatus)');

    await db.execute('''
      CREATE TABLE $tableMeterReadings (
        id TEXT PRIMARY KEY,
        meterId TEXT NOT NULL,
        ledgerId TEXT NOT NULL,
        valueTenths INTEGER NOT NULL,
        photoLocalPath TEXT,
        thumbPath TEXT,
        imageUrl TEXT,
        imageDeleteUrl TEXT,
        thumbUrl TEXT,
        takenAt INTEGER NOT NULL,
        source TEXT NOT NULL DEFAULT 'ocr',
        ocrRaw TEXT,
        confirmed INTEGER NOT NULL DEFAULT 1,
        isBaseline INTEGER NOT NULL DEFAULT 0,
        consumptionTenths INTEGER,
        amountVnd INTEGER,
        createdBy TEXT NOT NULL,
        syncStatus TEXT NOT NULL DEFAULT 'pending',
        deleted INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_meter_readings_meterId ON $tableMeterReadings(meterId)');
    await db.execute('CREATE INDEX idx_meter_readings_meterId_takenAt ON $tableMeterReadings(meterId, takenAt DESC)');
    await db.execute('CREATE INDEX idx_meter_readings_ledgerId ON $tableMeterReadings(ledgerId)');
    await db.execute('CREATE INDEX idx_meter_readings_syncStatus ON $tableMeterReadings(syncStatus)');
    await db.execute('CREATE INDEX idx_meter_readings_deleted ON $tableMeterReadings(deleted)');

    await db.execute('''
      CREATE TABLE $tableParcelOrders (
        id TEXT PRIMARY KEY,
        trackingCode TEXT NOT NULL,
        carrier TEXT NOT NULL,
        shopName TEXT,
        recipientName TEXT,
        recipientPhone TEXT,
        recipientAddress TEXT,
        amountToPay INTEGER NOT NULL DEFAULT 0,
        paymentType TEXT NOT NULL DEFAULT 'prepaid',
        orderId TEXT,
        productNames TEXT,
        status TEXT NOT NULL DEFAULT 'pending',
        checkedAt INTEGER,
        parcelPhotoPath TEXT,
        resultsJson TEXT,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_parcel_orders_status ON $tableParcelOrders(status)');
    await db.execute('CREATE INDEX idx_parcel_orders_trackingCode ON $tableParcelOrders(trackingCode)');
    await db.execute('CREATE INDEX idx_parcel_orders_createdAt ON $tableParcelOrders(createdAt DESC)');
  }

  /// Upgrade helper for migrating existing database to v3
  static Future<void> upgradeToV3(Database db) async {
    final columnsResult = await db.rawQuery('PRAGMA table_info($tableExpenses)');
    final existingColumns = columnsResult.map((c) => c['name'] as String).toSet();

    Future<void> addColumnIfNotExists(String column, String type) async {
      if (!existingColumns.contains(column)) {
        await db.execute('ALTER TABLE $tableExpenses ADD COLUMN $column $type');
      }
    }

    await addColumnIfNotExists('ledgerId', 'TEXT');
    await addColumnIfNotExists('createdBy', 'TEXT');
    await addColumnIfNotExists('createdByName', 'TEXT');
    await addColumnIfNotExists('updatedBy', 'TEXT');
    await addColumnIfNotExists('deleteRequestByUid', 'TEXT');
    await addColumnIfNotExists('deleteRequestByName', 'TEXT');
    await addColumnIfNotExists('deleteRequestAt', 'INTEGER');

    await db.execute('CREATE INDEX IF NOT EXISTS idx_expenses_ledgerId ON $tableExpenses(ledgerId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_expenses_createdBy ON $tableExpenses(createdBy)');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableLedgers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        ownerUid TEXT NOT NULL,
        type TEXT NOT NULL,
        memberUids TEXT NOT NULL,
        membersJson TEXT NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL,
        lastPulledAt INTEGER
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_ledgers_ownerUid ON $tableLedgers(ownerUid)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_ledgers_type ON $tableLedgers(type)');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableActivityLogs (
        id TEXT PRIMARY KEY,
        ledgerId TEXT NOT NULL,
        actorUid TEXT NOT NULL,
        actorName TEXT NOT NULL,
        action TEXT NOT NULL,
        expenseId TEXT,
        title TEXT,
        amountVnd INTEGER,
        beforeJson TEXT,
        afterJson TEXT,
        createdAt INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_activity_logs_ledgerId_createdAt ON $tableActivityLogs(ledgerId, createdAt DESC)');
  }

  /// Upgrade helper for migrating existing database to v4 (Phase D: Meters & Meter Readings)
  static Future<void> upgradeToV4(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableMeters (
        id TEXT PRIMARY KEY,
        ledgerId TEXT NOT NULL,
        name TEXT NOT NULL,
        kind TEXT NOT NULL,
        unitLabel TEXT NOT NULL,
        unitPrice INTEGER NOT NULL,
        fixedFee INTEGER NOT NULL DEFAULT 0,
        counterDigits INTEGER NOT NULL DEFAULT 5,
        hasRedDecimalDigit INTEGER NOT NULL DEFAULT 1,
        reminderDay INTEGER,
        reminderTime TEXT,
        createdBy TEXT NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL,
        deleted INTEGER NOT NULL DEFAULT 0,
        syncStatus TEXT NOT NULL DEFAULT 'pending'
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meters_ledgerId ON $tableMeters(ledgerId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meters_deleted ON $tableMeters(deleted)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meters_syncStatus ON $tableMeters(syncStatus)');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableMeterReadings (
        id TEXT PRIMARY KEY,
        meterId TEXT NOT NULL,
        ledgerId TEXT NOT NULL,
        valueTenths INTEGER NOT NULL,
        photoLocalPath TEXT,
        thumbPath TEXT,
        imageUrl TEXT,
        imageDeleteUrl TEXT,
        thumbUrl TEXT,
        takenAt INTEGER NOT NULL,
        source TEXT NOT NULL DEFAULT 'ocr',
        ocrRaw TEXT,
        confirmed INTEGER NOT NULL DEFAULT 1,
        isBaseline INTEGER NOT NULL DEFAULT 0,
        consumptionTenths INTEGER,
        amountVnd INTEGER,
        createdBy TEXT NOT NULL,
        syncStatus TEXT NOT NULL DEFAULT 'pending',
        deleted INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meter_readings_meterId ON $tableMeterReadings(meterId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meter_readings_meterId_takenAt ON $tableMeterReadings(meterId, takenAt DESC)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meter_readings_ledgerId ON $tableMeterReadings(ledgerId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meter_readings_syncStatus ON $tableMeterReadings(syncStatus)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meter_readings_deleted ON $tableMeterReadings(deleted)');
  }

  /// Upgrade helper for migrating existing database to v5 (Phase E: Parcel Orders)
  static Future<void> upgradeToV5(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableParcelOrders (
        id TEXT PRIMARY KEY,
        trackingCode TEXT NOT NULL,
        carrier TEXT NOT NULL,
        shopName TEXT,
        recipientName TEXT,
        recipientPhone TEXT,
        recipientAddress TEXT,
        amountToPay INTEGER NOT NULL DEFAULT 0,
        paymentType TEXT NOT NULL DEFAULT 'prepaid',
        orderId TEXT,
        productNames TEXT,
        status TEXT NOT NULL DEFAULT 'pending',
        checkedAt INTEGER,
        parcelPhotoPath TEXT,
        resultsJson TEXT,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_parcel_orders_status ON $tableParcelOrders(status)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_parcel_orders_trackingCode ON $tableParcelOrders(trackingCode)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_parcel_orders_createdAt ON $tableParcelOrders(createdAt DESC)');
  }

  /// G9 Migration: creates personal ledger and assigns legacy expenses to personal_{uid}
  static Future<void> migrateToPhaseC(Database db, String uid, String displayName) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final personalLedgerId = 'personal_$uid';
    final effectiveName = displayName.trim().isNotEmpty ? displayName.trim() : 'Bạn';

    // 1. Create personal ledger if not already existing
    final existingLedgers = await db.query(
      tableLedgers,
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [personalLedgerId],
      limit: 1,
    );

    if (existingLedgers.isEmpty) {
      final memberUidsJson = jsonEncode([uid]);
      final membersJson = jsonEncode({
        uid: {
          'name': effectiveName,
          'role': 'owner',
          'joinedAt': now,
        }
      });

      await db.insert(
        tableLedgers,
        {
          'id': personalLedgerId,
          'name': 'Chi tiêu cá nhân',
          'ownerUid': uid,
          'type': 'personal',
          'memberUids': memberUidsJson,
          'membersJson': membersJson,
          'createdAt': now,
          'updatedAt': now,
          'lastPulledAt': null,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    // 2. Atomically migrate unassigned/legacy expenses and re-push synced ones
    await db.transaction((txn) async {
      await txn.rawUpdate('''
        UPDATE $tableExpenses
        SET ledgerId = ?,
            createdBy = ?,
            createdByName = ?,
            updatedBy = COALESCE(updatedBy, ?),
            syncStatus = CASE WHEN syncStatus = 'synced' THEN 'pending' ELSE syncStatus END
        WHERE (ledgerId IS NULL OR ledgerId = '')
          AND (ownerUid = ? OR ownerUid IS NULL OR ownerUid = '')
      ''', [
        personalLedgerId,
        uid,
        effectiveName,
        uid,
        uid,
      ]);
    });
  }

  /// Claims all expenses with null or empty ownerUid and assigns them to the newly logged-in user.
  static Future<int> claimUnassignedExpenses(String uid) async {
    final db = await database;
    return await db.update(
      tableExpenses,
      {'ownerUid': uid},
      where: 'ownerUid IS NULL OR ownerUid = ""',
    );
  }

  /// For unit testing with in-memory or custom database instances
  static void setMockDatabase(Database? db) {
    _database = db;
  }
}
