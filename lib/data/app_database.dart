import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens (and lazily caches) the app's SQLite database.
class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  static const _fileName = 'finance_tracker.db';
  static const _version = 1;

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
  }

  /// Used by tests to point the singleton at an in-memory database.
  // ignore: use_setters_to_change_properties
  void overrideForTesting(Database db) => _db = db;

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
