import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/sale_record.dart';
import '../state/finance_controller.dart';
import '../theme.dart';
import '../utils/formatting.dart';

/// Add or edit a product record. Cost and sold price are captured per unit and
/// the profit preview updates live as you type.
///
/// Set [useScaffold] to `false` when embedding this form inside another page
/// (e.g. [RecordFormPage]) so it does not create its own app bar.
class SaleFormPage extends StatefulWidget {
  const SaleFormPage({super.key, this.existing, this.useScaffold = true});

  final SaleRecord? existing;
  final bool useScaffold;

  bool get isEditing => existing != null;

  @override
  State<SaleFormPage> createState() => _SaleFormPageState();
}

class _SaleFormPageState extends State<SaleFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _quantity;
  late final TextEditingController _cost;
  late final TextEditingController _price;
  late final TextEditingController _note;
  final _nameFocus = FocusNode();
  late DateTime _soldAt;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _name = TextEditingController(text: existing?.productName ?? '');
    _quantity = TextEditingController(text: '${existing?.quantity ?? 1}');
    _cost = TextEditingController(text: _initialNumber(existing?.unitCost));
    _price = TextEditingController(text: _initialNumber(existing?.unitPrice));
    _note = TextEditingController(text: existing?.note ?? '');
    _soldAt = existing?.soldAt ?? DateTime.now();
  }

  static String _initialNumber(double? value) =>
      value == null ? '' : _trim(value);

  static String _trim(double value) =>
      value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value';

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _cost.dispose();
    _price.dispose();
    _note.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  double get _costValue => double.tryParse(_cost.text.trim()) ?? 0;
  double get _priceValue => double.tryParse(_price.text.trim()) ?? 0;
  int get _quantityValue => int.tryParse(_quantity.text.trim()) ?? 0;
  double get _profitValue =>
      (_priceValue - _costValue) * (_quantityValue == 0 ? 1 : _quantityValue);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _soldAt,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      _soldAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _soldAt.hour,
        _soldAt.minute,
      );
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final controller = context.read<FinanceController>();
    final record = SaleRecord(
      id: widget.existing?.id,
      productName: _name.text.trim(),
      quantity: _quantityValue,
      unitCost: _costValue,
      unitPrice: _priceValue,
      soldAt: _soldAt,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
    );
    try {
      if (widget.isEditing) {
        await controller.updateSale(record);
      } else {
        await controller.addSale(record);
      }
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Fills cost and price from the last values used for that product.
  void _applySuggestion(String name) {
    final match = context.read<FinanceController>().suggestions.firstWhere(
      (s) => s.name.toLowerCase() == name.toLowerCase(),
      orElse: () => (name: '', cost: 0, price: 0),
    );
    if (match.name.isEmpty) return;
    setState(() {
      if (_cost.text.trim().isEmpty) _cost.text = _trim(match.cost);
      if (_price.text.trim().isEmpty) _price.text = _trim(match.price);
    });
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = context.watch<FinanceController>().suggestions;
    final form = Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _ProfitPreview(
              profit: _profitValue,
              revenue: _priceValue * (_quantityValue == 0 ? 1 : _quantityValue),
              cost: _costValue * (_quantityValue == 0 ? 1 : _quantityValue),
            ),
            const SizedBox(height: 20),
            RawAutocomplete<String>(
              textEditingController: _name,
              focusNode: _nameFocus,
              optionsBuilder: (value) {
                final query = value.text.trim().toLowerCase();
                if (query.isEmpty) return const Iterable<String>.empty();
                return suggestions
                    .map((s) => s.name)
                    .where((name) => name.toLowerCase().contains(query))
                    .take(5);
              },
              onSelected: _applySuggestion,
              fieldViewBuilder:
                  (context, textController, focusNode, onSubmitted) {
                    return TextFormField(
                      controller: textController,
                      focusNode: focusNode,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Product',
                        hintText: 'e.g. Coffee beans 1kg',
                        prefixIcon: Icon(Icons.inventory_2_outlined),
                      ),
                      validator: (value) =>
                          (value == null || value.trim().isEmpty)
                          ? 'Enter a product name'
                          : null,
                    );
                  },
              optionsViewBuilder: (context, onSelected, options) => Align(
                alignment: Alignment.topLeft,
                child: Card(
                  elevation: 4,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: ListView(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      children: [
                        for (final option in options)
                          ListTile(
                            dense: true,
                            title: Text(option),
                            onTap: () => onSelected(option),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _NumberField(
                    controller: _cost,
                    label: 'Cost / unit',
                    icon: Icons.south_west,
                    onChanged: () => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _NumberField(
                    controller: _price,
                    label: 'Sold / unit',
                    icon: Icons.north_east,
                    onChanged: () => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _NumberField(
              controller: _quantity,
              label: 'Quantity',
              icon: Icons.numbers,
              integer: true,
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 12),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              tileColor: Theme.of(
                context,
              ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
              leading: const Icon(Icons.event_outlined),
              title: const Text('Sale date'),
              subtitle: Text(formatDate(_soldAt)),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: _pickDate,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _note,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                prefixIcon: Icon(Icons.notes_outlined),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: Text(widget.isEditing ? 'Save changes' : 'Add record'),
            ),
          ],
        ),
      );

    if (!widget.useScaffold) return form;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit record' : 'Add product record'),
      ),
      body: form,
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.controller,
    required this.label,
    required this.icon,
    required this.onChanged,
    this.integer = false,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final VoidCallback onChanged;
  final bool integer;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: integer
          ? TextInputType.number
          : const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          integer ? RegExp(r'\d') : RegExp(r'[\d.]'),
        ),
      ],
      onChanged: (_) => onChanged(),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        prefixText: integer ? null : kCurrencySymbol,
      ),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) return 'Required';
        if (integer) {
          final parsed = int.tryParse(text);
          if (parsed == null || parsed <= 0) return 'Must be at least 1';
          return null;
        }
        final parsed = double.tryParse(text);
        if (parsed == null) return 'Invalid number';
        if (parsed < 0) return 'Cannot be negative';
        return null;
      },
    );
  }
}

/// Live profit/revenue/cost readout above the form fields.
class _ProfitPreview extends StatelessWidget {
  const _ProfitPreview({
    required this.profit,
    required this.revenue,
    required this.cost,
  });

  final double profit;
  final double revenue;
  final double cost;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = AppTheme.profitColor(profit);
    return Card(
      color: color.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(
              profit < 0 ? 'Loss on this record' : 'Profit on this record',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              formatMoney(profit),
              style: theme.textTheme.headlineMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Revenue ${formatMoney(revenue)} · Cost ${formatMoney(cost)}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
