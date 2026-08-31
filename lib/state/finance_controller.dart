import 'package:flutter/foundation.dart';

import '../data/expense_repository.dart';
import '../data/sale_repository.dart';
import '../models/expense.dart';
import '../models/sale_record.dart';
import '../models/summary.dart';
import '../utils/formatting.dart';

/// Holds every figure the dashboard needs and reloads them after any write.
class FinanceController extends ChangeNotifier {
  FinanceController({
    SaleRepository? repository,
    ExpenseRepository? expenseRepository,
  }) : _repository = repository ?? SaleRepository(),
       _expenseRepository = expenseRepository ?? ExpenseRepository();

  final SaleRepository _repository;
  final ExpenseRepository _expenseRepository;

  bool _loading = true;
  Object? _error;
  Period _period = Period.daily;
  Totals _allTime = const Totals();
  Totals _periodTotals = const Totals();
  List<PeriodBucket> _series = const [];
  List<ProductTotals> _topProducts = const [];
  List<SaleRecord> _recent = const [];
  List<Expense> _recentExpenses = const [];
  List<({String name, double cost, double price})> _suggestions = const [];

  // Filtering state for RecordsPage
  DateTime? _filterStartDate;
  DateTime? _filterEndDate;
  String _filterMode = 'all'; // 'all', 'custom', 'month', 'year'
  int? _filterMonth;
  int? _filterYear;

  bool get loading => _loading;
  Object? get error => _error;
  Period get period => _period;

  // Filter getters
  String get filterMode => _filterMode;
  DateTime? get filterStartDate => _filterStartDate;
  DateTime? get filterEndDate => _filterEndDate;
  int? get filterMonth => _filterMonth;
  int? get filterYear => _filterYear;

  // Calculated filter range for queries
  DateTime? get filterStart => _getFilterStart();
  DateTime? get filterEnd => _getFilterEnd();

  /// Lifetime revenue, cost, expenses and profit across every record.
  Totals get allTime => _allTime;

  /// Totals for the current day / month / year, matching [period].
  Totals get periodTotals => _periodTotals;
  String get periodLabel => currentRangeLabel(_period);

  List<PeriodBucket> get series => _series;
  List<ProductTotals> get topProducts => _topProducts;
  List<SaleRecord> get recent => _recent;
  List<Expense> get recentExpenses => _recentExpenses;
  List<({String name, double cost, double price})> get suggestions =>
      _suggestions;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final range = currentRange(_period);
      final filterStart = _getFilterStart();
      final filterEnd = _getFilterEnd();

      final results = await Future.wait([
        _repository.totals(),
        _expenseRepository.totalExpenses(),
        _repository.totals(start: range.start, end: range.end),
        _expenseRepository.totalExpenses(start: range.start, end: range.end),
        _repository.series(_period, limit: seriesLength(_period)),
        _expenseRepository.series(_period, limit: seriesLength(_period)),
        _repository.topProducts(start: range.start, end: range.end),
        _repository.sales(limit: 30, start: filterStart, end: filterEnd),
        _expenseRepository.expenses(limit: 30, start: filterStart, end: filterEnd),
        _repository.productSuggestions(),
      ]);

      final allTimeSales = results[0] as Totals;
      final allTimeExpenses = results[1] as double;
      _allTime = _combineTotals(allTimeSales, allTimeExpenses);

      final periodSales = results[2] as Totals;
      final periodExpenses = results[3] as double;
      _periodTotals = _combineTotals(periodSales, periodExpenses);

      final salesSeries = results[4] as List<PeriodBucket>;
      final expenseSeries = results[5] as List<PeriodBucket>;
      _series = _mergeSeries(salesSeries, expenseSeries);

      _topProducts = results[6] as List<ProductTotals>;
      _recent = results[7] as List<SaleRecord>;
      _recentExpenses = results[8] as List<Expense>;
      _suggestions = results[9] as List<({String name, double cost, double price})>;
    } catch (error, stack) {
      _error = error;
      debugPrintStack(stackTrace: stack, label: error.toString());
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  static Totals _combineTotals(Totals sales, double expenses) {
    return Totals(
      revenue: sales.revenue,
      cost: sales.cost,
      expenses: expenses,
      units: sales.units,
      records: sales.records,
    );
  }

  static List<PeriodBucket> _mergeSeries(
    List<PeriodBucket> sales,
    List<PeriodBucket> expenses,
  ) {
    final map = <String, PeriodBucket>{};
    for (final bucket in sales) {
      map[bucket.key] = bucket;
    }
    for (final bucket in expenses) {
      if (map.containsKey(bucket.key)) {
        final existing = map[bucket.key]!;
        map[bucket.key] = existing.copyWith(
          totals: existing.totals.copyWith(
            expenses: bucket.totals.expenses,
          ),
        );
      } else {
        map[bucket.key] = bucket;
      }
    }
    return map.values.toList()..sort((a, b) => a.start.compareTo(b.start));
  }

  DateTime? _getFilterStart() {
    switch (_filterMode) {
      case 'all':
        return null;
      case 'custom':
        return _filterStartDate;
      case 'month':
        if (_filterMonth != null && _filterYear != null) {
          return DateTime(_filterYear!, _filterMonth!, 1);
        }
        return null;
      case 'year':
        if (_filterYear != null) {
          return DateTime(_filterYear!, 1, 1);
        }
        return null;
      default:
        return null;
    }
  }

  DateTime? _getFilterEnd() {
    switch (_filterMode) {
      case 'all':
        return null;
      case 'custom':
        return _filterEndDate;
      case 'month':
        if (_filterMonth != null && _filterYear != null) {
          final nextMonth = _filterMonth! == 12 ? 1 : _filterMonth! + 1;
          final nextYear = _filterMonth! == 12 ? _filterYear! + 1 : _filterYear!;
          return DateTime(nextYear, nextMonth, 1);
        }
        return null;
      case 'year':
        if (_filterYear != null) {
          return DateTime(_filterYear! + 1, 1, 1);
        }
        return null;
      default:
        return null;
    }
  }

  Future<void> setPeriod(Period period) async {
    if (_period == period) return;
    _period = period;
    await load();
  }

  Future<void> setFilter({
    required String mode,
    DateTime? startDate,
    DateTime? endDate,
    int? month,
    int? year,
  }) async {
    _filterMode = mode;
    _filterStartDate = startDate;
    _filterEndDate = endDate;
    _filterMonth = month;
    _filterYear = year;
    await load();
  }

  void clearFilter() async {
    _filterMode = 'all';
    _filterStartDate = null;
    _filterEndDate = null;
    _filterMonth = null;
    _filterYear = null;
    await load();
  }

  Future<void> addSale(SaleRecord record) async {
    await _repository.addSale(record);
    await load();
  }

  Future<void> updateSale(SaleRecord record) async {
    await _repository.updateSale(record);
    await load();
  }

  Future<void> deleteSale(int id) async {
    await _repository.deleteSale(id);
    await load();
  }

  Future<void> addExpense(Expense expense) async {
    await _expenseRepository.addExpense(expense);
    await load();
  }

  Future<void> updateExpense(Expense expense) async {
    await _expenseRepository.updateExpense(expense);
    await load();
  }

  Future<void> deleteExpense(int id) async {
    await _expenseRepository.deleteExpense(id);
    await load();
  }
}
