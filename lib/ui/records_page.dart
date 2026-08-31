import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/expense.dart';
import '../models/sale_record.dart';
import '../state/finance_controller.dart';
import '../utils/formatting.dart';
import 'expense_form_page.dart';
import 'record_form_page.dart';
import 'sale_form_page.dart';
import 'widgets/expense_tile.dart';
import 'widgets/sale_tile.dart';

/// The 30 most recent product sales and expenses, grouped by day, with filtering.
class RecordsPage extends StatelessWidget {
  const RecordsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<FinanceController>();
    final items = _combinedRecords(controller);

    if (controller.loading && items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.receipt_long_outlined,
                size: 48,
                color: Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(height: 12),
              const Text(
                'No records yet.\nTap "Add record" to log your first sale.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final groups = <String, _DayRecords>{};
    for (final item in items) {
      final date = formatDate(item.at);
      final group = groups.putIfAbsent(date, () => _DayRecords());
      if (item.sale != null) {
        group.sales.add(item.sale!);
      } else if (item.expense != null) {
        group.expenses.add(item.expense!);
      }
    }

    return RefreshIndicator(
      onRefresh: controller.load,
      child: Column(
        children: [
          _FilterBar(controller: controller),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                for (final entry in groups.entries) ...[
                  _DayHeader(
                    label: entry.key,
                    salesProfit: entry.value.sales.fold<double>(
                      0,
                      (sum, r) => sum + r.profit,
                    ),
                    expenses: entry.value.expenses.fold<double>(
                      0,
                      (sum, e) => sum + e.amount,
                    ),
                  ),
                  for (final sale in entry.value.sales)
                    SaleTile(
                      record: sale,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SaleFormPage(existing: sale),
                        ),
                      ),
                      onDelete: () => controller.deleteSale(sale.id!),
                    ),
                  for (final expense in entry.value.expenses)
                    ExpenseTile(
                      expense: expense,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ExpenseFormPage(existing: expense),
                        ),
                      ),
                      onDelete: () => controller.deleteExpense(expense.id!),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<_RecordItem> _combinedRecords(FinanceController controller) {
    final sales = controller.recent;
    final expenses = controller.recentExpenses;
    final items = <_RecordItem>[
      for (final sale in sales)
        _RecordItem(at: sale.soldAt, sale: sale),
      for (final expense in expenses)
        _RecordItem(at: expense.spentAt, expense: expense),
    ];
    items.sort((a, b) => b.at.compareTo(a.at));
    return items;
  }
}

class _RecordItem {
  _RecordItem({required this.at, this.sale, this.expense});

  final DateTime at;
  final SaleRecord? sale;
  final Expense? expense;
}

class _DayRecords {
  final List<SaleRecord> sales = [];
  final List<Expense> expenses = [];
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.label,
    required this.salesProfit,
    required this.expenses,
  });

  final String label;
  final double salesProfit;
  final double expenses;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final net = salesProfit - expenses;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            formatSignedMoney(net),
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.controller});

  final FinanceController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasFilter = controller.filterMode != 'all';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _getFilterLabel(controller),
              style: theme.textTheme.titleMedium,
            ),
          ),
          if (hasFilter)
            TextButton.icon(
              onPressed: () => controller.clearFilter(),
              icon: const Icon(Icons.clear),
              label: const Text('Clear'),
            ),
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: () => _showFilterSheet(context, controller),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add record or expense',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RecordFormPage()),
            ),
          ),
        ],
      ),
    );
  }

  String _getFilterLabel(FinanceController controller) {
    switch (controller.filterMode) {
      case 'all':
        return 'All Records';
      case 'custom':
        return 'Custom Range';
      case 'month':
        if (controller.filterMonth != null && controller.filterYear != null) {
          return '${_monthName(controller.filterMonth!)} ${controller.filterYear}';
        }
        return 'Filter by Month';
      case 'year':
        return controller.filterYear != null
            ? '${controller.filterYear} Records'
            : 'Filter by Year';
      default:
        return 'All Records';
    }
  }

  String _monthName(int month) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    return months[month - 1];
  }

  void _showFilterSheet(BuildContext context, FinanceController controller) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => _FilterSheet(controller: controller),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.controller});

  final FinanceController controller;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  String _selectedMode = 'all';
  DateTime? _startDate;
  DateTime? _endDate;
  int? _selectedMonth;
  int? _selectedYear;

  @override
  void initState() {
    super.initState();
    _selectedMode = widget.controller.filterMode;
    _startDate = widget.controller.filterStartDate;
    _endDate = widget.controller.filterEndDate;
    _selectedMonth = widget.controller.filterMonth;
    _selectedYear = widget.controller.filterYear;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentYear = DateTime.now().year;

    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        top: 16,
        left: 16,
        right: 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Filter Records',
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'all', label: Text('All')),
              ButtonSegment(value: 'custom', label: Text('Custom')),
              ButtonSegment(value: 'month', label: Text('Month')),
              ButtonSegment(value: 'year', label: Text('Year')),
            ],
            selected: {_selectedMode},
            onSelectionChanged: (Set<String> selected) {
              setState(() {
                _selectedMode = selected.first;
              });
            },
          ),
          const SizedBox(height: 16),
          if (_selectedMode == 'custom') ...[
            ListTile(
              title: const Text('Start Date'),
              trailing: Text(
                _startDate != null ? formatDate(_startDate!) : 'Not set',
              ),
              onTap: () => _pickDate(context, true),
            ),
            ListTile(
              title: const Text('End Date'),
              trailing: Text(
                _endDate != null ? formatDate(_endDate!) : 'Not set',
              ),
              onTap: () => _pickDate(context, false),
            ),
          ] else if (_selectedMode == 'month') ...[
            DropdownButtonFormField<int>(
              initialValue: _selectedMonth,
              decoration: const InputDecoration(labelText: 'Month'),
              items: List.generate(12, (index) {
                final month = index + 1;
                return DropdownMenuItem(
                  value: month,
                  child: Text(_monthName(month)),
                );
              }),
              onChanged: (value) => setState(() => _selectedMonth = value),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: _selectedYear,
              decoration: const InputDecoration(labelText: 'Year'),
              items: List.generate(5, (index) {
                final year = currentYear - index;
                return DropdownMenuItem(
                  value: year,
                  child: Text('$year'),
                );
              }),
              onChanged: (value) => setState(() => _selectedYear = value),
            ),
          ] else if (_selectedMode == 'year') ...[
            DropdownButtonFormField<int>(
              initialValue: _selectedYear,
              decoration: const InputDecoration(labelText: 'Year'),
              items: List.generate(5, (index) {
                final year = currentYear - index;
                return DropdownMenuItem(
                  value: year,
                  child: Text('$year'),
                );
              }),
              onChanged: (value) => setState(() => _selectedYear = value),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _applyFilter,
            child: const Text('Apply Filter'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  String _monthName(int month) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    return months[month - 1];
  }

  Future<void> _pickDate(BuildContext context, bool isStart) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startDate = picked;
        } else {
          _endDate = picked;
        }
      });
    }
  }

  void _applyFilter() {
    widget.controller.setFilter(
      mode: _selectedMode,
      startDate: _startDate,
      endDate: _endDate,
      month: _selectedMonth,
      year: _selectedYear,
    );
    Navigator.pop(context);
  }
}
