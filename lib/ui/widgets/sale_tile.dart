import 'package:flutter/material.dart';

import '../../models/sale_record.dart';
import '../../theme.dart';
import '../../utils/formatting.dart';

/// One sale row: product, quantity, cost/price breakdown and profit.
class SaleTile extends StatelessWidget {
  const SaleTile({
    super.key,
    required this.record,
    this.onTap,
    this.onDelete,
  });

  final SaleRecord record;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = AppTheme.profitColor(record.profit);

    final tile = ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        foregroundColor: color,
        child: Text(
          '${record.quantity}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      title: Text(
        record.productName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${formatMoney(record.unitCost)} → ${formatMoney(record.unitPrice)}'
        ' · ${formatDate(record.soldAt)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            formatSignedMoney(record.profit),
            style: theme.textTheme.titleSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            'sold ${formatMoney(record.revenue)}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );

    if (onDelete == null) return tile;

    return Dismissible(
      key: ValueKey(record.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: AppTheme.loss.withValues(alpha: 0.15),
        child: const Icon(Icons.delete_outline, color: AppTheme.loss),
      ),
      confirmDismiss: (_) => showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete record?'),
          content: Text(
            '${record.quantity} × ${record.productName} will be removed from '
            'all reports.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ).then((value) => value ?? false),
      onDismissed: (_) => onDelete!(),
      child: tile,
    );
  }
}
