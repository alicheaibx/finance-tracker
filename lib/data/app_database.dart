import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens (and lazily caches) the app's SQLite database.
class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  static const _fileName = 'finance_tracker.db';
  static const _version = 2;

  Database? _db;

  Future<Database> get database async => _db ??= await _open();

  /// Must be called before the first query on desktop, where sqflite needs the
  /// FFI implementation instead of a platform plugin.
  static void registerPlatformOverrides() {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
  }

  Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), _fileName);
    return openDatabase(
      path,
      version: _version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) => createSchema(db),
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createExpensesTable(db);
        }
      },
    );
  }

  static Future<void> createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        default_cost REAL NOT NULL DEFAULT 0,
        default_price REAL NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_name TEXT NOT NULL,
        quantity INTEGER NOT NULL CHECK (quantity > 0),
        unit_cost REAL NOT NULL CHECK (unit_cost >= 0),
        unit_price REAL NOT NULL CHECK (unit_price >= 0),
        sold_at INTEGER NOT NULL,
        note TEXT
      )
    ''');
    await db.execute('CREATE INDEX idx_sales_sold_at ON sales (sold_at)');
    await db.execute('CREATE INDEX idx_sales_product ON sales (product_name)');
    await _createExpensesTable(db);
  }

  static Future<void> _createExpensesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        amount REAL NOT NULL CHECK (amount >= 0),
        spent_at INTEGER NOT NULL,
        note TEXT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_expenses_spent_at ON expenses (spent_at)');
  }

  /// Used by tests to point the singleton at an in-memory database.
  // ignore: use_setters_to_change_properties
  void overrideForTesting(Database db) => _db = db;

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  /// Writes a consistent snapshot of the live database to [destinationPath].
  ///
  /// Uses SQLite's `VACUUM INTO`, which is safe to run against an open
  /// connection (unlike copying the file directly, which can race with
  /// pending writes or a not-yet-checkpointed WAL file).
  Future<void> backupTo(String destinationPath) async {
    final db = await database;
    final destination = File(destinationPath);
    if (destination.existsSync()) await destination.delete();
    await db.execute('VACUUM INTO ?', [destinationPath]);
  }

  /// Replaces the live database with the contents of [backupFile].
  ///
  /// Closes the current connection first so the file can be safely
  /// overwritten; the next call to [database] transparently reopens it.
  Future<void> restoreFrom(File backupFile) async {
    await close();
    final path = p.join(await getDatabasesPath(), _fileName);
    await backupFile.copy(path);
    // SQLite may have left a WAL/SHM file alongside the old database; drop
    // them so the restored file isn't mixed with stale write-ahead data.
    for (final suffix in ['-wal', '-shm', '-journal']) {
      final sidecar = File('$path$suffix');
      if (sidecar.existsSync()) await sidecar.delete();
    }
  }
}
