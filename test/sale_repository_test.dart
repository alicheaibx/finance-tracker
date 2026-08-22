import 'package:finance_tracker/data/app_database.dart';
import 'package:finance_tracker/data/sale_repository.dart';
import 'package:finance_tracker/models/sale_record.dart';
import 'package:finance_tracker/models/summary.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late SaleRepository repo;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => AppDatabase.createSchema(db),
      ),
    );
    AppDatabase.instance.overrideForTesting(db);
    repo = SaleRepository();
  });

  tearDown(() => db.close());

  SaleRecord sale({
    String name = 'Widget',
    int quantity = 1,
    double cost = 10,
    double price = 15,
    DateTime? at,
  }) => SaleRecord(
    productName: name,
    quantity: quantity,
    unitCost: cost,
    unitPrice: price,
    soldAt: at ?? DateTime.now(),
  );

  test('profit is revenue minus cost, scaled by quantity', () {
    final record = sale(quantity: 3, cost: 10, price: 15);
    expect(record.totalCost, 30);
    expect(record.revenue, 45);
    expect(record.profit, 15);
  });

  test('all-time totals aggregate every record', () async {
    await repo.addSale(sale(quantity: 2, cost: 10, price: 15));
    await repo.addSale(sale(name: 'Gadget', cost: 100, price: 90));

    final totals = await repo.totals();
    expect(totals.records, 2);
    expect(totals.units, 3);
    expect(totals.revenue, 120); // 2*15 + 90
    expect(totals.cost, 120); // 2*10 + 100
    expect(totals.profit, 0);
  });

  test('a loss-making sale produces a negative profit', () async {
    await repo.addSale(sale(cost: 50, price: 20));
    expect((await repo.totals()).profit, -30);
  });

  test('range filtering excludes records outside the window', () async {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    await repo.addSale(sale(price: 15, at: today));
    await repo.addSale(
      sale(price: 100, at: start.subtract(const Duration(days: 2))),
    );

    final todayTotals = await repo.totals(
      start: start,
      end: start.add(const Duration(days: 1)),
    );
    expect(todayTotals.records, 1);
    expect(todayTotals.revenue, 15);
    expect((await repo.totals()).revenue, 115);
  });

  test('daily series buckets by calendar day in chronological order', () async {
    final today = DateTime.now();
    final yesterday = today.subtract(const Duration(days: 1));
    await repo.addSale(sale(price: 15, at: yesterday));
    await repo.addSale(sale(price: 20, at: today));
    await repo.addSale(sale(price: 30, at: today));

    final series = await repo.series(Period.daily);
    expect(series.length, 2);
    expect(series.first.start.day, yesterday.day);
    expect(series.first.totals.revenue, 15);
    expect(series.last.totals.revenue, 50);
    expect(series.last.totals.records, 2);
  });

  test('monthly and yearly series collapse the same records', () async {
    final now = DateTime.now();
    await repo.addSale(sale(price: 15, at: now));
    await repo.addSale(sale(price: 25, at: DateTime(now.year, 1, 15)));

    final monthly = await repo.series(Period.monthly);
    final yearly = await repo.series(Period.yearly);
    expect(monthly.length, greaterThanOrEqualTo(1));
    expect(yearly.length, 1);
    expect(yearly.single.totals.revenue, 40);
  });

  test('series respects the limit and keeps the newest buckets', () async {
    final today = DateTime.now();
    for (var i = 0; i < 5; i++) {
      await repo.addSale(
        sale(price: 10.0 + i, at: today.subtract(Duration(days: i))),
      );
    }
    final series = await repo.series(Period.daily, limit: 3);
    expect(series.length, 3);
    expect(series.last.totals.revenue, 10); // today, the newest bucket
  });

  test('top products rank by profit', () async {
    await repo.addSale(sale(name: 'Low', cost: 10, price: 12));
    await repo.addSale(sale(name: 'High', cost: 10, price: 40));

    final top = await repo.topProducts();
    expect(top.first.productName, 'High');
    expect(top.first.totals.profit, 30);
  });

  test('adding a sale remembers the product for autofill', () async {
    await repo.addSale(sale(name: 'Coffee', cost: 8, price: 12));
    await repo.addSale(sale(name: 'Coffee', cost: 9, price: 13));

    final suggestions = await repo.productSuggestions();
    expect(suggestions.length, 1);
    expect(suggestions.single.cost, 9); // latest values win
    expect(suggestions.single.price, 13);
  });

  test('update and delete keep totals consistent', () async {
    final id = await repo.addSale(sale(cost: 10, price: 15));
    final stored = (await repo.sales()).single;
    await repo.updateSale(stored.copyWith(unitPrice: 25));
    expect((await repo.totals()).profit, 15);

    await repo.deleteSale(id);
    expect((await repo.totals()).records, 0);
  });
}
