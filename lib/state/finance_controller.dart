import 'package:flutter/foundation.dart';

import '../data/sale_repository.dart';
import '../models/sale_record.dart';
import '../models/summary.dart';
import '../utils/formatting.dart';

/// Holds every figure the dashboard needs and reloads them after any write.
class FinanceController extends ChangeNotifier {
  FinanceController({SaleRepository? repository})
    : _repository = repository ?? SaleRepository();

  final SaleRepository _repository;

  bool _loading = true;
  Object? _error;
  Period _period = Period.daily;
  Totals _allTime = const Totals();
  Totals _periodTotals = const Totals();
  List<PeriodBucket> _series = const [];
  List<ProductTotals> _topProducts = const [];
  List<SaleRecord> _recent = const [];
  List<({String name, double cost, double price})> _suggestions = const [];

  bool get loading => _loading;
  Object? get error => _error;
  Period get period => _period;

  /// Lifetime revenue, cost and profit across every record.
  Totals get allTime => _allTime;

  /// Totals for the current day / month / year, matching [period].
  Totals get periodTotals => _periodTotals;
  String get periodLabel => currentRangeLabel(_period);

  List<PeriodBucket> get series => _series;
  List<ProductTotals> get topProducts => _topProducts;
  List<SaleRecord> get recent => _recent;
  List<({String name, double cost, double price})> get suggestions =>
      _suggestions;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final range = currentRange(_period);
      final results = await Future.wait([
        _repository.totals(),
        _repository.totals(start: range.start, end: range.end),
        _repository.series(_period, limit: seriesLength(_period)),
        _repository.topProducts(start: range.start, end: range.end),
        _repository.sales(limit: 30),
        _repository.productSuggestions(),
      ]);
      _allTime = results[0] as Totals;
      _periodTotals = results[1] as Totals;
      _series = results[2] as List<PeriodBucket>;
      _topProducts = results[3] as List<ProductTotals>;
      _recent = results[4] as List<SaleRecord>;
      _suggestions =
          results[5] as List<({String name, double cost, double price})>;
    } catch (error, stack) {
      _error = error;
      debugPrintStack(stackTrace: stack, label: error.toString());
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> setPeriod(Period period) async {
    if (_period == period) return;
    _period = period;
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
}
