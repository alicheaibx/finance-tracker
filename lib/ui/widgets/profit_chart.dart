import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../models/summary.dart';
import '../../theme.dart';
import '../../utils/formatting.dart';

/// Grouped bars per period bucket: revenue, cost and the resulting profit.
class ProfitChart extends StatelessWidget {
  const ProfitChart({super.key, required this.buckets});

  final List<PeriodBucket> buckets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxValue = buckets.fold<double>(0, (max, bucket) {
      final local = [
        bucket.totals.revenue,
        bucket.totals.cost,
        bucket.totals.profit.abs(),
      ].reduce((a, b) => a > b ? a : b);
      return local > max ? local : max;
    });
    final minProfit = buckets.fold<double>(
      0,
      (min, b) => b.totals.profit < min ? b.totals.profit : min,
    );

    return SizedBox(
      height: 220,
      child: BarChart(
        BarChartData(
          alignment: BarChartAlignment.spaceBetween,
          maxY: maxValue == 0 ? 10 : maxValue * 1.2,
          minY: minProfit * 1.2,
          groupsSpace: 12,
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => theme.colorScheme.inverseSurface,
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final bucket = buckets[groupIndex];
                final name = switch (rodIndex) {
                  0 => 'Revenue',
                  1 => 'Cost',
                  _ => 'Profit',
                };
                return BarTooltipItem(
                  '${bucket.longLabel}\n$name ${formatMoney(rod.toY)}',
                  TextStyle(
                    color: theme.colorScheme.onInverseSurface,
                    fontSize: 12,
                  ),
                );
              },
            ),
          ),
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 52,
                getTitlesWidget: (value, meta) {
                  if (value == meta.max || value == meta.min) {
                    return const SizedBox.shrink();
                  }
                  return Text(
                    formatMoneyCompact(value),
                    style: theme.textTheme.labelSmall,
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 28,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= buckets.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      buckets[index].label,
                      style: theme.textTheme.labelSmall,
                    ),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < buckets.length; i++)
              BarChartGroupData(
                x: i,
                barsSpace: 2,
                barRods: [
                  _rod(buckets[i].totals.revenue, AppTheme.revenue),
                  _rod(buckets[i].totals.cost, AppTheme.cost),
                  _rod(
                    buckets[i].totals.profit,
                    AppTheme.profitColor(buckets[i].totals.profit),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  BarChartRodData _rod(double value, Color color) => BarChartRodData(
    toY: value,
    color: color,
    width: 7,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
  );
}

/// Colour key shown under [ProfitChart].
class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      children: const [
        _LegendDot(color: AppTheme.revenue, label: 'Revenue'),
        _LegendDot(color: AppTheme.cost, label: 'Cost'),
        _LegendDot(color: AppTheme.profit, label: 'Profit'),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
