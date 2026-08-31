import 'package:flutter/material.dart';

import '../../models/expense.dart';
import '../../theme.dart';
import '../../utils/formatting.dart';

class ExpenseTile extends StatelessWidget {
  const ExpenseTile({
    super.key,
    required this.expense,
    this.onTap,
    this.onDelete,
  });

  final Expense expense;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dismissible(
      key: ValueKey('expense-${expense.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete?.call(),
      background: Container(
        color: AppTheme.loss,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: AppTheme.loss.withValues(alpha: 0.15),
          foregroundColor: AppTheme.loss,
          child: const Icon(Icons.money_off_outlined),
        ),
        title: Text(
          expense.title,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          [
            if (expense.note != null && expense.note!.isNotEmpty) expense.note,
            formatDateTime(expense.spentAt),
          ].where((s) => s != null).join(' · '),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text(
          '-${formatMoney(expense.amount)}',
          style: theme.textTheme.titleMedium?.copyWith(
            color: AppTheme.loss,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
