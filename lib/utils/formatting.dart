import 'package:intl/intl.dart';

import '../models/summary.dart';

/// Currency symbol used across the app. Change this one constant to re-brand
/// the app for another currency.
const String kCurrencySymbol = '\$';

final NumberFormat _money = NumberFormat.currency(
  symbol: kCurrencySymbol,
  decimalDigits: 2,
);
final NumberFormat _compact = NumberFormat.compactCurrency(
  symbol: kCurrencySymbol,
);

String formatMoney(double value) => _money.format(value);

/// Shorter form (e.g. `$1.2K`) for chart axes and tight cards.
String formatMoneyCompact(double value) => _compact.format(value);

String formatSignedMoney(double value) =>
    '${value < 0 ? '-' : '+'}${_money.format(value.abs())}';

String formatPercent(double? value) =>
    value == null ? '—' : '${value.toStringAsFixed(1)}%';

String formatDate(DateTime date) => DateFormat.yMMMd().format(date);

String formatDateTime(DateTime date) => DateFormat.yMMMd().add_jm().format(date);

/// Inclusive-start / exclusive-end range covering the current [period].
({DateTime start, DateTime end}) currentRange(Period period, {DateTime? now}) {
  final today = now ?? DateTime.now();
  return switch (period) {
    Period.daily => (
      start: DateTime(today.year, today.month, today.day),
      end: DateTime(today.year, today.month, today.day + 1),
    ),
    Period.monthly => (
      start: DateTime(today.year, today.month),
      end: DateTime(today.year, today.month + 1),
    ),
    Period.yearly => (
      start: DateTime(today.year),
      end: DateTime(today.year + 1),
    ),
  };
}

/// How many buckets of history the dashboard chart shows per granularity.
int seriesLength(Period period) => switch (period) {
  Period.daily => 14,
  Period.monthly => 12,
  Period.yearly => 5,
};

String currentRangeLabel(Period period, {DateTime? now}) {
  final today = now ?? DateTime.now();
  return switch (period) {
    Period.daily => 'Today',
    Period.monthly => DateFormat.yMMMM().format(today),
    Period.yearly => DateFormat.y().format(today),
  };
}
