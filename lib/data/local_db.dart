import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class LocalDb {
  static const String _dbName = 'locket_note.db';
  static const int dbVersion = 2;

  static const String tableExpenses = 'expenses';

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
        updatedAt INTEGER NOT NULL
      )
    ''');

    await db.execute('CREATE INDEX idx_expenses_takenAt ON $tableExpenses(takenAt)');
    await db.execute('CREATE INDEX idx_expenses_syncStatus ON $tableExpenses(syncStatus)');
    await db.execute('CREATE INDEX idx_expenses_category ON $tableExpenses(category)');
    await db.execute('CREATE INDEX idx_expenses_ownerUid ON $tableExpenses(ownerUid)');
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
