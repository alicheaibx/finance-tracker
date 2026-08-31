import 'package:intl/intl.dart';

/// The time granularity used for grouping and reporting.
enum Period {
  daily('Daily'),
  monthly('Monthly'),
  yearly('Yearly');

  const Period(this.label);
  final String label;
}

/// Aggregated revenue/cost/expenses/profit over a time range or bucket.
class Totals {
  const Totals({
    this.revenue = 0,
    this.cost = 0,
    this.expenses = 0,
    this.units = 0,
    this.records = 0,
  });

  final double revenue;
  final double cost;
  final double expenses;
  final int units;
  final int records;

  double get profit => revenue - cost - expenses;

  /// Profit as a percentage of revenue. Null when nothing was sold.
  double? get margin => revenue == 0 ? null : profit / revenue * 100;

  bool get isEmpty => records == 0 && expenses == 0;

  factory Totals.fromMap(Map<String, Object?> map) {
    return Totals(
      revenue: (map['revenue'] as num?)?.toDouble() ?? 0,
      cost: (map['cost'] as num?)?.toDouble() ?? 0,
      expenses: (map['expenses'] as num?)?.toDouble() ?? 0,
      units: (map['units'] as num?)?.toInt() ?? 0,
      records: (map['records'] as num?)?.toInt() ?? 0,
    );
  }

  Totals copyWith({
    double? revenue,
    double? cost,
    double? expenses,
    int? units,
    int? records,
  }) {
    return Totals(
      revenue: revenue ?? this.revenue,
      cost: cost ?? this.cost,
      expenses: expenses ?? this.expenses,
      units: units ?? this.units,
      records: records ?? this.records,
    );
  }
}

/// Totals for one bucket of a [Period] series, e.g. a single day or month.
class PeriodBucket {
  const PeriodBucket({
    required this.key,
    required this.start,
    required this.period,
    required this.totals,
  });

  /// The raw SQLite bucket key: `2026-08-22`, `2026-08` or `2026`.
  final String key;

  /// Local start of the bucket, useful for sorting and axis labels.
  final DateTime start;
  final Period period;
  final Totals totals;

  String get label => switch (period) {
    Period.daily => DateFormat.MMMd().format(start),
    Period.monthly => DateFormat.MMM().format(start),
    Period.yearly => DateFormat.y().format(start),
  };

  String get longLabel => switch (period) {
    Period.daily => DateFormat.yMMMd().format(start),
    Period.monthly => DateFormat.yMMM().format(start),
    Period.yearly => DateFormat.y().format(start),
  };

  static DateTime parseKey(String key, Period period) {
    final parts = key.split('-').map(int.parse).toList();
    return switch (period) {
      Period.daily => DateTime(parts[0], parts[1], parts[2]),
      Period.monthly => DateTime(parts[0], parts[1]),
      Period.yearly => DateTime(parts[0]),
    };
  }

  factory PeriodBucket.fromMap(Map<String, Object?> map, Period period) {
    final key = map['bucket'] as String;
    return PeriodBucket(
      key: key,
      start: parseKey(key, period),
      period: period,
      totals: Totals.fromMap(map),
    );
  }

  PeriodBucket copyWith({Totals? totals}) {
    return PeriodBucket(
      key: key,
      start: start,
      period: period,
      totals: totals ?? this.totals,
    );
  }
}

/// Per-product roll-up used by the "top products" breakdown.
class ProductTotals {
  const ProductTotals({required this.productName, required this.totals});

  final String productName;
  final Totals totals;

  factory ProductTotals.fromMap(Map<String, Object?> map) {
    return ProductTotals(
      productName: map['product_name'] as String,
      totals: Totals.fromMap(map),
    );
  }
}
