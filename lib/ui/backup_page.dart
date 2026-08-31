import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/backup_service.dart';
import '../state/finance_controller.dart';
import '../theme.dart';
import '../utils/formatting.dart';

/// Export the full dataset (JSON, raw database, or a PDF report) and restore
/// from a previous JSON or database backup.
class BackupPage extends StatefulWidget {
  const BackupPage({super.key});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final _service = BackupService();
  bool _busy = false;
  String? _status;

  Future<void> _run(String label, Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      await action();
      if (!mounted) return;
      setState(() => _status = '$label complete.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _status = '$label failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share(File file, String text) => SharePlus.instance.share(
    ShareParams(files: [XFile(file.path)], text: text),
  );

  Future<void> _exportJson() => _run('Export', () async {
    final file = await _service.exportJson();
    await _share(file, 'FinTrack data backup (JSON)');
  });

  Future<void> _exportDatabase() => _run('Backup', () async {
    final file = await _service.exportDatabaseFile();
    await _share(file, 'FinTrack database backup');
  });

  Future<void> _exportPdf() async {
    final scope = await _showPdfScopeDialog(context);
    if (scope == null) return;
    await _run('PDF export', () async {
      final file = await _service.exportPdfReport(
        start: scope.start,
        end: scope.end,
      );
      await _share(file, 'FinTrack sales report');
    });
  }

  Future<void> _importJson() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
      dialogTitle: 'Select a FinTrack JSON backup',
    );
    if (picked?.path == null) return;
    if (!await _confirmOverwrite()) return;

    await _run('Import', () async {
      final count = await _service.importJson(File(picked!.path!));
      if (!mounted) return;
      await context.read<FinanceController>().load();
      setState(() => _status = 'Imported $count record(s) from JSON.');
    });
  }

  Future<void> _restoreDatabase() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['db'],
      dialogTitle: 'Select a FinTrack database backup',
    );
    if (picked?.path == null) return;
    if (!await _confirmOverwrite()) return;

    await _run('Restore', () async {
      await _service.restoreDatabaseFile(File(picked!.path!));
      if (!mounted) return;
      await context.read<FinanceController>().load();
      setState(() => _status = 'Database restored.');
    });
  }

  Future<bool> _confirmOverwrite() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace all data?'),
        content: const Text(
          'This overwrites every product and sale currently stored on this '
          'device with the contents of the selected file. This cannot be '
          'undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (_busy) const LinearProgressIndicator(),
        if (_status != null) ...[
          const SizedBox(height: 12),
          Text(
            _status!,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 12),
        _Section(
          title: 'Back up',
          subtitle: 'Save a copy of your data to share, print or store safely.',
          children: [
            _ActionTile(
              icon: Icons.data_object,
              color: AppTheme.revenue,
              title: 'Export data as JSON',
              subtitle: 'Full backup you can restore on any device.',
              onTap: _busy ? null : _exportJson,
            ),
            _ActionTile(
              icon: Icons.storage_outlined,
              color: AppTheme.cost,
              title: 'Back up database file',
              subtitle: 'Exact copy of the on-device SQLite file.',
              onTap: _busy ? null : _exportDatabase,
            ),
            _ActionTile(
              icon: Icons.picture_as_pdf_outlined,
              color: AppTheme.loss,
              title: 'Export sales report as PDF',
              subtitle:
                  'All, one day, one month, one year, or a custom date range.',
              onTap: _busy ? null : _exportPdf,
            ),
          ],
        ),
        const SizedBox(height: 20),
        _Section(
          title: 'Restore',
          subtitle: 'Replace everything on this device with a backup file.',
          children: [
            _ActionTile(
              icon: Icons.file_upload_outlined,
              color: AppTheme.revenue,
              title: 'Restore from JSON backup',
              subtitle: 'Pick a .json file exported by FinTrack.',
              onTap: _busy ? null : _importJson,
            ),
            _ActionTile(
              icon: Icons.settings_backup_restore,
              color: AppTheme.cost,
              title: 'Restore database file',
              subtitle: 'Pick a .db file exported by FinTrack.',
              onTap: _busy ? null : _restoreDatabase,
            ),
          ],
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Card(child: Column(children: children)),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
    );
  }
}

class _ScopeTile extends StatelessWidget {
  const _ScopeTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
      ),
      title: Text(label),
    );
  }
}

class _PdfScope {
  const _PdfScope({this.start, this.end});
  final DateTime? start;
  final DateTime? end;
}

enum _ScopeType { all, day, month, year, custom }

Future<_PdfScope?> _showPdfScopeDialog(BuildContext context) async {
  return showDialog<_PdfScope>(
    context: context,
    builder: (context) => const _PdfScopeDialog(),
  );
}

class _PdfScopeDialog extends StatefulWidget {
  const _PdfScopeDialog();

  @override
  State<_PdfScopeDialog> createState() => _PdfScopeDialogState();
}

class _PdfScopeDialogState extends State<_PdfScopeDialog> {
  _ScopeType _type = _ScopeType.all;
  DateTime? _day;
  int _month = DateTime.now().month;
  int _year = DateTime.now().year;
  DateTime? _customStart;
  DateTime? _customEnd;

  int get _minYear => _year - 10;
  int get _maxYear => _year + 10;

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(_minYear, 1, 1),
      lastDate: DateTime(_maxYear, 12, 31),
    );
    if (picked != null) setState(() => _day = picked);
  }

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _customStart ?? now,
      firstDate: DateTime(_minYear, 1, 1),
      lastDate: DateTime(_maxYear, 12, 31),
    );
    if (picked != null) setState(() => _customStart = picked);
  }

  Future<void> _pickEnd() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _customEnd ?? now,
      firstDate: DateTime(_minYear, 1, 1),
      lastDate: DateTime(_maxYear, 12, 31),
    );
    if (picked != null) setState(() => _customEnd = picked);
  }

  _PdfScope? _buildScope() {
    switch (_type) {
      case _ScopeType.all:
        return const _PdfScope();
      case _ScopeType.day:
        if (_day == null) return null;
        final start = DateTime(_day!.year, _day!.month, _day!.day);
        return _PdfScope(start: start, end: start.add(const Duration(days: 1)));
      case _ScopeType.month:
        final start = DateTime(_year, _month, 1);
        final end = DateTime(_year, _month + 1, 1);
        return _PdfScope(start: start, end: end);
      case _ScopeType.year:
        final start = DateTime(_year, 1, 1);
        final end = DateTime(_year + 1, 1, 1);
        return _PdfScope(start: start, end: end);
      case _ScopeType.custom:
        if (_customStart == null || _customEnd == null) return null;
        if (_customStart!.isAfter(_customEnd!)) return null;
        final start = DateTime(
          _customStart!.year,
          _customStart!.month,
          _customStart!.day,
        );
        final end = DateTime(
          _customEnd!.year,
          _customEnd!.month,
          _customEnd!.day + 1,
        );
        return _PdfScope(start: start, end: end);
    }
  }

  @override
  Widget build(BuildContext context) {
    final years = List.generate(21, (i) => _year - 10 + i);
    final months = List.generate(12, (i) => i + 1);

    Widget picker = const SizedBox.shrink();
    switch (_type) {
      case _ScopeType.day:
        picker = OutlinedButton.icon(
          onPressed: _pickDay,
          icon: const Icon(Icons.calendar_today),
          label: Text(
            _day == null ? 'Select a day' : formatDate(_day!),
          ),
        );
      case _ScopeType.month:
        picker = Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Month', style: TextStyle(fontSize: 12)),
                  DropdownButton<int>(
                    value: _month,
                    isExpanded: true,
                    items: [
                      for (final m in months)
                        DropdownMenuItem(value: m, child: Text(m.toString())),
                    ],
                    onChanged: (v) => setState(() => _month = v ?? _month),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Year', style: TextStyle(fontSize: 12)),
                  DropdownButton<int>(
                    value: _year,
                    isExpanded: true,
                    items: [
                      for (final y in years)
                        DropdownMenuItem(value: y, child: Text(y.toString())),
                    ],
                    onChanged: (v) => setState(() => _year = v ?? _year),
                  ),
                ],
              ),
            ),
          ],
        );
      case _ScopeType.year:
        picker = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Year', style: TextStyle(fontSize: 12)),
            DropdownButton<int>(
              value: _year,
              isExpanded: true,
              items: [
                for (final y in years)
                  DropdownMenuItem(value: y, child: Text(y.toString())),
              ],
              onChanged: (v) => setState(() => _year = v ?? _year),
            ),
          ],
        );
      case _ScopeType.custom:
        picker = Column(
          children: [
            OutlinedButton.icon(
              onPressed: _pickStart,
              icon: const Icon(Icons.calendar_today),
              label: Text(
                _customStart == null
                    ? 'Select start date'
                    : 'Start: ${formatDate(_customStart!)}',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pickEnd,
              icon: const Icon(Icons.calendar_today),
              label: Text(
                _customEnd == null
                    ? 'Select end date'
                    : 'End: ${formatDate(_customEnd!)}',
              ),
            ),
          ],
        );
      case _ScopeType.all:
        picker = const SizedBox.shrink();
    }

    return AlertDialog(
      title: const Text('PDF report scope'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ScopeTile(
              label: 'All records',
              selected: _type == _ScopeType.all,
              onTap: () => setState(() => _type = _ScopeType.all),
            ),
            _ScopeTile(
              label: 'Specific day',
              selected: _type == _ScopeType.day,
              onTap: () => setState(() => _type = _ScopeType.day),
            ),
            _ScopeTile(
              label: 'Specific month',
              selected: _type == _ScopeType.month,
              onTap: () => setState(() => _type = _ScopeType.month),
            ),
            _ScopeTile(
              label: 'Specific year',
              selected: _type == _ScopeType.year,
              onTap: () => setState(() => _type = _ScopeType.year),
            ),
            _ScopeTile(
              label: 'Custom date range',
              selected: _type == _ScopeType.custom,
              onTap: () => setState(() => _type = _ScopeType.custom),
            ),
            const SizedBox(height: 16),
            picker,
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final scope = _buildScope();
            if (scope != null) Navigator.pop(context, scope);
          },
          child: const Text('Export'),
        ),
      ],
    );
  }
}
