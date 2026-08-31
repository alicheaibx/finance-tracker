import 'package:flutter/material.dart';

import 'expense_form_page.dart';
import 'sale_form_page.dart';

/// Unified page for adding a sale or an expense, switched via a dropdown menu.
class RecordFormPage extends StatefulWidget {
  const RecordFormPage({super.key});

  @override
  State<RecordFormPage> createState() => _RecordFormPageState();
}

class _RecordFormPageState extends State<RecordFormPage> {
  String _type = 'sale'; // 'sale' or 'expense'

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Add '),
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _type,
                isDense: true,
                icon: const Icon(Icons.arrow_drop_down),
                style: theme.textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'sale',
                    child: Text('Record'),
                  ),
                  DropdownMenuItem(
                    value: 'expense',
                    child: Text('Expense'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _type = value);
                },
              ),
            ),
          ],
        ),
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: _type == 'sale'
            ? const SaleFormPage(useScaffold: false)
            : const ExpenseFormPage(useScaffold: false),
      ),
    );
  }
}
