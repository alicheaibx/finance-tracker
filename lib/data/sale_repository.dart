import 'package:sqflite/sqflite.dart';

import '../models/sale_record.dart';
import '../models/summary.dart';
import 'app_database.dart';

/// All reads/writes for sales, plus the SQL roll-ups that power the reports.
class SaleRepository {
  SaleRepository({AppDatabase? db}) : _source = db ?? AppDatabase.instance;

  final AppDatabase _source;

  Future<Database> get _db => _source.database;

  // Revenue/cost/profit are always derived from quantity so a record can never
  // disagree with its own totals.
  static const _aggregates = '''
    COALESCE(SUM(quantity * unit_price), 0) AS revenue,
    COALESCE(SUM(quantity * unit_cost), 0) AS cost,
    COALESCE(SUM(quantity), 0) AS units,
    COUNT(*) AS records
  ''';

  static String _bucketExpr(Period period) {
    final format = switch (period) {
      Period.daily => '%Y-%m-%d',
      Period.monthly => '%Y-%m',
      Period.yearly => '%Y',
    };
    return "strftime('$format', sold_at / 1000, 'unixepoch', 'localtime')";
  }

  static ({String clause, List<Object?> args}) _range(
    DateTime? start,
    DateTime? end,
  ) {
    final clauses = <String>[];
    final args = <Object?>[];
    if (start != null) {
      clauses.add('sold_at >= ?');
      args.add(start.millisecondsSinceEpoch);
    }
    if (end != null) {
      clauses.add('sold_at < ?');
      args.add(end.millisecondsSinceEpoch);
    }
    return (
      clause: clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}',
      args: args,
    );
  }

  Future<int> addSale(SaleRecord record) async {
    final db = await _db;
    return db.transaction((txn) async {
      await txn.insert('products', {
        'name': record.productName,
        'default_cost': record.unitCost,
        'default_price': record.unitPrice,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return txn.insert('sales', record.toMap());
    });
  }

  Future<void> updateSale(SaleRecord record) async {
    assert(record.id != null, 'Cannot update a record without an id');
    final db = await _db;
    await db.update(
      'sales',
      record.toMap(),
      where: 'id = ?',
      whereArgs: [record.id],
    );
  }

  Future<void> deleteSale(int id) async {
    final db = await _db;
    await db.delete('sales', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<SaleRecord>> sales({
    DateTime? start,
    DateTime? end,
    int? limit,
  }) async {
    final db = await _db;
    final range = _range(start, end);
    final rows = await db.rawQuery(
      'SELECT * FROM sales ${range.clause} ORDER BY sold_at DESC, id DESC'
      '${limit == null ? '' : ' LIMIT $limit'}',
      range.args,
    );
    return rows.map(SaleRecord.fromMap).toList();
  }

  Future<Totals> totals({DateTime? start, DateTime? end}) async {
    final db = await _db;
    final range = _range(start, end);
    final rows = await db.rawQuery(
      'SELECT $_aggregates FROM sales ${range.clause}',
      range.args,
    );
    return Totals.fromMap(rows.first);
  }

  /// Revenue/cost/profit grouped by day, month or year (most recent last).
  Future<List<PeriodBucket>> series(
    Period period, {
    DateTime? start,
    DateTime? end,
    int? limit,
  }) async {
    final db = await _db;
    final range = _range(start, end);
    final bucket = _bucketExpr(period);
    // Take the newest buckets, then flip back to chronological order so charts
    // read left-to-right.
    final rows = await db.rawQuery(
      'SELECT $bucket AS bucket, $_aggregates FROM sales ${range.clause} '
      'GROUP BY bucket ORDER BY bucket DESC'
      '${limit == null ? '' : ' LIMIT $limit'}',
      range.args,
    );
    return rows.reversed.map((row) => PeriodBucket.fromMap(row, period)).toList();
  }

  Future<List<ProductTotals>> topProducts({
    DateTime? start,
    DateTime? end,
    int limit = 5,
  }) async {
    final db = await _db;
    final range = _range(start, end);
    final rows = await db.rawQuery(
      'SELECT product_name, $_aggregates FROM sales ${range.clause} '
      'GROUP BY product_name ORDER BY (revenue - cost) DESC LIMIT $limit',
      range.args,
    );
    return rows.map(ProductTotals.fromMap).toList();
  }

  /// Previously used products with their last cost/price, for form autofill.
  Future<List<({String name, double cost, double price})>>
  productSuggestions() async {
    final db = await _db;
    final rows = await db.query('products', orderBy: 'name COLLATE NOCASE');
    return rows
        .map(
          (row) => (
            name: row['name'] as String,
            cost: (row['default_cost'] as num).toDouble(),
            price: (row['default_price'] as num).toDouble(),
          ),
        )
        .toList();
  }
}
