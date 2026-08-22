import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/sale_record.dart';
import '../state/finance_controller.dart';
import '../utils/formatting.dart';
import 'sale_form_page.dart';
import 'widgets/sale_tile.dart';

/// The 30 most recent product records, grouped by day.
class RecordsPage extends StatelessWidget {
  const RecordsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<FinanceController>();
    final records = controller.recent;

    if (controller.loading && records.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (records.isEmpty) {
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

    final groups = <String, List<SaleRecord>>{};
    for (final record in records) {
      groups.putIfAbsent(formatDate(record.soldAt), () => []).add(record);
    }

    return RefreshIndicator(
      onRefresh: controller.load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          for (final entry in groups.entries) ...[
            _DayHeader(
              label: entry.key,
              profit: entry.value.fold<double>(0, (sum, r) => sum + r.profit),
            ),
            for (final record in entry.value)
              SaleTile(
                record: record,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SaleFormPage(existing: record),
                  ),
                ),
                onDelete: () => controller.deleteSale(record.id!),
              ),
          ],
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label, required this.profit});

  final String label;
  final double profit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
            formatSignedMoney(profit),
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
