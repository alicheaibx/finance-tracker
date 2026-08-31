import 'package:sqflite/sqflite.dart';

import '../models/expense.dart';
import '../models/summary.dart';
import 'app_database.dart';

/// All reads/writes for expenses, plus the roll-ups that affect profit.
class ExpenseRepository {
  ExpenseRepository({AppDatabase? db}) : _source = db ?? AppDatabase.instance;

  final AppDatabase _source;

  Future<Database> get _db => _source.database;

  static ({String clause, List<Object?> args}) _range(
    DateTime? start,
    DateTime? end,
  ) {
    final clauses = <String>[];
    final args = <Object?>[];
    if (start != null) {
      clauses.add('spent_at >= ?');
      args.add(start.millisecondsSinceEpoch);
    }
    if (end != null) {
      clauses.add('spent_at < ?');
      args.add(end.millisecondsSinceEpoch);
    }
    return (
      clause: clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}',
      args: args,
    );
  }

  static String _bucketExpr(Period period) {
    final format = switch (period) {
      Period.daily => '%Y-%m-%d',
      Period.monthly => '%Y-%m',
      Period.yearly => '%Y',
    };
    return "strftime('$format', spent_at / 1000, 'unixepoch', 'localtime')";
  }

  Future<int> addExpense(Expense expense) async {
    final db = await _db;
    return db.insert('expenses', expense.toMap());
  }

  Future<void> updateExpense(Expense expense) async {
    assert(expense.id != null, 'Cannot update an expense without an id');
    final db = await _db;
    await db.update(
      'expenses',
      expense.toMap(),
      where: 'id = ?',
      whereArgs: [expense.id],
    );
  }

  Future<void> deleteExpense(int id) async {
    final db = await _db;
    await db.delete('expenses', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Expense>> expenses({
    DateTime? start,
    DateTime? end,
    int? limit,
  }) async {
    final db = await _db;
    final range = _range(start, end);
    final rows = await db.rawQuery(
      'SELECT * FROM expenses ${range.clause} ORDER BY spent_at DESC, id DESC'
      '${limit == null ? '' : ' LIMIT $limit'}',
      range.args,
    );
    return rows.map(Expense.fromMap).toList();
  }

  Future<double> totalExpenses({DateTime? start, DateTime? end}) async {
    final db = await _db;
    final range = _range(start, end);
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS total FROM expenses ${range.clause}',
      range.args,
    );
    return (rows.first['total'] as num).toDouble();
  }

  /// Expense totals grouped by day, month or year (most recent last).
  Future<List<PeriodBucket>> series(
    Period period, {
    DateTime? start,
    DateTime? end,
    int? limit,
  }) async {
    final db = await _db;
    final range = _range(start, end);
    final bucket = _bucketExpr(period);
    final rows = await db.rawQuery(
      'SELECT $bucket AS bucket, COALESCE(SUM(amount), 0) AS expenses '
      'FROM expenses ${range.clause} '
      'GROUP BY bucket ORDER BY bucket DESC'
      '${limit == null ? '' : ' LIMIT $limit'}',
      range.args,
    );
    return rows.reversed.map((row) {
      final key = row['bucket'] as String;
      return PeriodBucket(
        key: key,
        start: PeriodBucket.parseKey(key, period),
        period: period,
        totals: Totals(
          revenue: 0,
          cost: 0,
          units: 0,
          records: 0,
          expenses: (row['expenses'] as num).toDouble(),
        ),
      );
    }).toList();
  }
}
