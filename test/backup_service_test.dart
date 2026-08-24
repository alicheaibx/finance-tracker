import 'dart:io';

import 'package:finance_tracker/data/app_database.dart';
import 'package:finance_tracker/data/backup_service.dart';
import 'package:finance_tracker/data/sale_repository.dart';
import 'package:finance_tracker/models/sale_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late String dbPath;
  late Directory exportDir;

  BackupService backupService() =>
      BackupService(exportDirectory: () async => exportDir);

  Future<void> deleteDbFiles() async {
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      final file = File('$dbPath$suffix');
      if (file.existsSync()) file.deleteSync();
    }
  }

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dbPath = p.join(await getDatabasesPath(), 'finance_tracker.db');
    await deleteDbFiles();
    exportDir = Directory.systemTemp.createTempSync('fintrack_backup_test_');
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    await deleteDbFiles();
    if (exportDir.existsSync()) exportDir.deleteSync(recursive: true);
  });

  SaleRecord sale({
    required String name,
    required double cost,
    required double price,
    int quantity = 1,
  }) => SaleRecord(
    productName: name,
    quantity: quantity,
    unitCost: cost,
    unitPrice: price,
    soldAt: DateTime.now(),
  );

  test('JSON export/import round-trips products and sales', () async {
    final repository = SaleRepository();
    final backup = backupService();

    await repository.addSale(
      sale(name: 'Coffee', cost: 5, price: 12, quantity: 3),
    );
    await repository.addSale(sale(name: 'Tea', cost: 3, price: 8));

    final file = await backup.exportJson();
    expect(file.existsSync(), isTrue);

    // Wipe the live data so the import below can't accidentally pass by
    // leaving old rows in place.
    for (final record in await repository.sales()) {
      await repository.deleteSale(record.id!);
    }
    expect((await repository.totals()).records, 0);

    final imported = await backup.importJson(file);
    expect(imported, 2);

    final totals = await repository.totals();
    expect(totals.records, 2);
    expect(totals.revenue, 3 * 12 + 8);
  });

  test('importJson rejects a file that is not a FinTrack backup', () async {
    final backup = backupService();
    await AppDatabase.instance.database; // ensure the db exists

    final bogus = File(p.join(Directory.systemTemp.path, 'bogus_backup.json'))
      ..writeAsStringSync('{"hello": "world"}');
    addTearDown(bogus.deleteSync);

    expect(
      () => backup.importJson(bogus),
      throwsA(isA<InvalidBackupException>()),
    );
  });

  test('database backup/restore round-trips through a snapshot file', () async {
    final repository = SaleRepository();
    final backup = backupService();

    await repository.addSale(
      sale(name: 'Widget', cost: 10, price: 25, quantity: 2),
    );

    final snapshot = await backup.exportDatabaseFile();
    expect(snapshot.existsSync(), isTrue);

    await repository.addSale(sale(name: 'Extra', cost: 1, price: 2));
    expect((await repository.totals()).records, 2);

    await backup.restoreDatabaseFile(snapshot);

    // The connection is reopened lazily on the next query.
    final totals = await repository.totals();
    expect(totals.records, 1);
    expect(totals.revenue, 50);
  });

  test('restoreDatabaseFile rejects a missing file', () async {
    final backup = backupService();
    expect(
      () => backup.restoreDatabaseFile(File(p.join(dbPath, 'nope.db'))),
      throwsA(isA<InvalidBackupException>()),
    );
  });

  test('PDF report is generated with real content', () async {
    final repository = SaleRepository();
    final backup = backupService();
    await repository.addSale(sale(name: 'Coffee', cost: 5, price: 12));

    final file = await backup.exportPdfReport();

    expect(file.existsSync(), isTrue);
    final bytes = await file.readAsBytes();
    expect(bytes.length, greaterThan(100));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
