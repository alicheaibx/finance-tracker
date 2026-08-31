import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/summary.dart';
import '../state/finance_controller.dart';
import '../theme.dart';
import '../utils/formatting.dart';
import 'widgets/profit_chart.dart';
import 'widgets/stat_card.dart';

/// Reports screen: lifetime profit, current-period figures, a revenue/cost/
/// profit chart and the best performing products.
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<FinanceController>();

    if (controller.loading && controller.allTime.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (controller.error != null) {
      return _ErrorView(
        message: '${controller.error}',
        onRetry: controller.load,
      );
    }

    final totals = controller.periodTotals;
    return RefreshIndicator(
      onRefresh: controller.load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          _TotalProfitCard(totals: controller.allTime),
          const SizedBox(height: 16),
          _PeriodSelector(
            period: controller.period,
            onChanged: controller.setPeriod,
          ),
          const SizedBox(height: 12),
          Text(
            controller.periodLabel,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.3,
            children: [
              StatCard(
                label: 'Sales',
                value: formatMoney(totals.revenue),
                icon: Icons.trending_up,
                color: AppTheme.revenue,
                caption: '${totals.units} units · ${totals.records} records',
              ),
              StatCard(
                label: 'Costs',
                value: formatMoney(totals.cost),
                icon: Icons.shopping_bag_outlined,
                color: AppTheme.cost,
              ),
              StatCard(
                label: 'Expenses',
                value: formatMoney(totals.expenses),
                icon: Icons.money_off_outlined,
                color: AppTheme.loss,
              ),
              StatCard(
                label: 'Profit',
                value: formatMoney(totals.profit),
                icon: Icons.savings_outlined,
                color: AppTheme.profitColor(totals.profit),
              ),
              StatCard(
                label: 'Margin',
                value: formatPercent(totals.margin),
                icon: Icons.percent,
                color: AppTheme.seed,
                caption: 'profit ÷ sales',
              ),
            ],
          ),
          const SizedBox(height: 16),
          _ChartCard(
            period: controller.period,
            buckets: controller.series,
          ),
          const SizedBox(height: 16),
          _TopProductsCard(
            products: controller.topProducts,
            periodLabel: controller.periodLabel,
          ),
        ],
      ),
    );
  }
}

class _TotalProfitCard extends StatelessWidget {
  const _TotalProfitCard({required this.totals});

  final Totals totals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppTheme.brandDark, AppTheme.seed],
          ),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.account_balance_wallet_outlined,
                    color: Colors.white70, size: 18),
                const SizedBox(width: 8),
                Text(
                  'Total profit (all time)',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatMoney(totals.profit),
                style: theme.textTheme.displaySmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _MiniStat(label: 'Sales', value: formatMoney(totals.revenue)),
                const SizedBox(width: 24),
                _MiniStat(label: 'Costs', value: formatMoney(totals.cost)),
                const SizedBox(width: 24),
                _MiniStat(label: 'Expenses', value: formatMoney(totals.expenses)),
                const SizedBox(width: 24),
                _MiniStat(label: 'Margin', value: formatPercent(totals.margin)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(color: Colors.white70),
        ),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({required this.period, required this.onChanged});

  final Period period;
  final ValueChanged<Period> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<Period>(
      segments: [
        for (final value in Period.values)
          ButtonSegment(value: value, label: Text(value.label)),
      ],
      selected: {period},
      showSelectedIcon: false,
      onSelectionChanged: (selection) => onChanged(selection.first),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.period, required this.buckets});

  final Period period;
  final List<PeriodBucket> buckets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              switch (period) {
                Period.daily => 'Last 14 days',
                Period.monthly => 'Last 12 months',
                Period.yearly => 'Last 5 years',
              },
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            if (buckets.isEmpty)
              const _EmptyHint(
                icon: Icons.bar_chart_outlined,
                message: 'Add a product record to see your trend.',
              )
            else ...[
              ProfitChart(buckets: buckets),
              const SizedBox(height: 12),
              const ChartLegend(),
            ],
          ],
        ),
      ),
    );
  }
}

class _TopProductsCard extends StatelessWidget {
  const _TopProductsCard({required this.products, required this.periodLabel});

  final List<ProductTotals> products;
  final String periodLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Most profitable · $periodLabel',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            if (products.isEmpty)
              const _EmptyHint(
                icon: Icons.inventory_2_outlined,
                message: 'No sales in this period yet.',
              )
            else
              for (final product in products)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              product.productName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${product.totals.units} units · '
                              'sales ${formatMoney(product.totals.revenue)} · '
                              'cost ${formatMoney(product.totals.cost)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatSignedMoney(product.totals.profit),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: AppTheme.profitColor(product.totals.profit),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Column(
          children: [
            Icon(icon, size: 32, color: theme.colorScheme.outline),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 40, color: AppTheme.loss),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
