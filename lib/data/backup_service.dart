import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_text_shaper/pdf_text_shaper.dart';
import 'package:sqflite/sqflite.dart';

import '../utils/formatting.dart';
import 'app_database.dart';
import 'expense_repository.dart';
import 'sale_repository.dart';

/// Thrown when a file picked for restore isn't a recognizable FinTrack
/// backup.
class InvalidBackupException implements Exception {
  const InvalidBackupException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Exports the full dataset as JSON, backs up/restores the raw SQLite file,
/// and renders a shareable PDF sales report.
///
/// JSON and database exports are round-trippable (import replaces all data);
/// the PDF is a one-way, human-readable report for printing or sharing.
class BackupService {
  BackupService({
    AppDatabase? database,
    SaleRepository? repository,
    ExpenseRepository? expenseRepository,
    Future<Directory> Function()? exportDirectory,
  }) : _database = database ?? AppDatabase.instance,
       _repository = repository ?? SaleRepository(),
       _expenseRepository = expenseRepository ?? ExpenseRepository(),
       _exportDirectory = exportDirectory ?? getTemporaryDirectory;

  final AppDatabase _database;
  final SaleRepository _repository;
  final ExpenseRepository _expenseRepository;

  /// Where generated files are written before sharing. Overridable in tests
  /// to avoid depending on the `path_provider` platform channel.
  final Future<Directory> Function() _exportDirectory;

  static const _schemaVersion = 2;

  Future<Database> get _db => _database.database;

  /// Load the Arabic font for PDF generation. The font is shaped with
  /// HarfBuzz so Arabic joins and renders correctly.
  Future<ShapedFont?> _loadArabicFont() async {
    try {
      final fontData = await rootBundle.load('assets/fonts/arabic.ttf');
      final bytes = fontData.buffer.asUint8List();
      return ShapedFont.fromBytes(bytes, name: 'Arabic');
    } catch (e) {
      // Font not available in tests; the fallback uses plain pw.Text.
      return null;
    }
  }

  Future<Directory> get _exportDir async {
    final dir = await _exportDirectory();
    final exportDir = Directory(p.join(dir.path, 'exports'));
    if (!exportDir.existsSync()) {
      exportDir.createSync(recursive: true);
    }
    return exportDir;
  }

  String _timestamp() => DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());

  // ---- JSON backup/restore ----

  /// Writes every product, sale and expense to a timestamped `.json` file and
  /// returns it, ready to share.
  Future<File> exportJson() async {
    final db = await _db;
    final products = await db.query('products');
    final sales = await db.query('sales');
    final expenses = await db.query('expenses');
    final payload = {
      'app': 'finance_tracker',
      'schemaVersion': _schemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'products': products,
      'sales': sales,
      'expenses': expenses,
    };
    final file = File(
      p.join((await _exportDir).path, 'fintrack_backup_${_timestamp()}.json'),
    );
    return file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
    );
  }

  /// Replaces all products, sales and expenses with the contents of [file].
  ///
  /// Returns the number of sale records imported. Throws
  /// [InvalidBackupException] if [file] isn't a FinTrack JSON backup.
  Future<int> importJson(File file) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(await file.readAsString());
    } on FormatException {
      throw const InvalidBackupException('That file is not valid JSON.');
    }
    if (decoded is! Map || decoded['sales'] is! List) {
      throw const InvalidBackupException('Not a FinTrack backup file.');
    }

    final products = (decoded['products'] as List? ?? [])
        .cast<Map<String, Object?>>();
    final sales = (decoded['sales'] as List).cast<Map<String, Object?>>();
    final expenses = (decoded['expenses'] as List? ?? [])
        .cast<Map<String, Object?>>();

    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('sales');
      await txn.delete('expenses');
      await txn.delete('products');
      for (final product in products) {
        await txn.insert('products', {
          'name': product['name'],
          'default_cost': product['default_cost'] ?? 0,
          'default_price': product['default_price'] ?? 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final sale in sales) {
        await txn.insert('sales', {
          'product_name': sale['product_name'],
          'quantity': sale['quantity'],
          'unit_cost': sale['unit_cost'],
          'unit_price': sale['unit_price'],
          'sold_at': sale['sold_at'],
          'note': sale['note'],
        });
      }
      for (final expense in expenses) {
        await txn.insert('expenses', {
          'title': expense['title'],
          'amount': expense['amount'],
          'spent_at': expense['spent_at'],
          'note': expense['note'],
        });
      }
    });
    return sales.length;
  }

  // ---- Raw database backup/restore ----

  /// Writes a consistent snapshot of the live database to a timestamped
  /// `.db` file and returns it, ready to share.
  Future<File> exportDatabaseFile() async {
    final path = p.join(
      (await _exportDir).path,
      'fintrack_backup_${_timestamp()}.db',
    );
    await _database.backupTo(path);
    return File(path);
  }

  /// Replaces the live database with [file]. The caller must reload any
  /// state (e.g. `FinanceController.load()`) afterwards.
  Future<void> restoreDatabaseFile(File file) async {
    if (!await file.exists()) {
      throw const InvalidBackupException('That file could not be found.');
    }
    await _database.restoreFrom(file);
  }

  // ---- PDF report (export only) ----

  pw.Widget _pdfText(
    String text, {
    required ShapedFont? font,
    required double fontSize,
    pw.Alignment align = pw.Alignment.centerLeft,
    PdfColor? color,
  }) {
    final child = font != null
        ? ShapedText(
            text,
            style: ShapedTextStyle(
              font: font,
              fontSize: fontSize,
              color: color ?? PdfColors.black,
            ),
          )
        : pw.Text(
            text,
            style: pw.TextStyle(fontSize: fontSize, color: color),
          );
    return pw.Align(alignment: align, child: child);
  }

  List<pw.TableRow> _pdfTableRows({
    required ShapedFont? font,
    required List<String> headers,
    required List<List<String>> rows,
    required double fontSize,
  }) {
    pw.Widget cell(String text) => pw.Padding(
          padding: const pw.EdgeInsets.all(4),
          child: _pdfText(
            text,
            font: font,
            fontSize: fontSize,
            align: pw.Alignment.centerRight,
          ),
        );

    return [
      pw.TableRow(
        children: [
          for (final h in headers)
            pw.Padding(
              padding: const pw.EdgeInsets.all(4),
              child: _pdfText(
                h,
                font: font,
                fontSize: fontSize,
                align: pw.Alignment.centerRight,
              ),
            ),
        ],
      ),
      for (final row in rows)
        pw.TableRow(
          children: [for (final v in row) cell(v)],
        ),
    ];
  }

  /// Renders a sales and expenses report to a timestamped `.pdf` file and
  /// returns it, ready to share or print.
  ///
  /// Optionally filter by date range using [start] and [end].
  /// Arabic text is shaped with HarfBuzz for correct joining.
  Future<File> exportPdfReport({DateTime? start, DateTime? end}) async {
    final arabicFont = await _loadArabicFont();
    try {
      final salesTotals = await _repository.totals(start: start, end: end);
      final expensesTotal = await _expenseRepository.totalExpenses(
        start: start,
        end: end,
      );
      final totals = salesTotals.copyWith(expenses: expensesTotal);
      final sales = await _repository.sales(start: start, end: end);
      final expenses = await _expenseRepository.expenses(start: start, end: end);
      final doc = pw.Document();

      final tableBorder = pw.TableBorder.all(width: 0.5);

      final totalRows = _pdfTableRows(
        font: arabicFont,
        headers: [
          'Sales / المبيعات',
          'Costs / التكاليف',
          'Expenses / المصروفات',
          'Profit / الربح',
          'Margin / الهامش',
        ],
        rows: [
          [
            formatMoney(totals.revenue),
            formatMoney(totals.cost),
            formatMoney(totals.expenses),
            formatMoney(totals.profit),
            formatPercent(totals.margin),
          ],
        ],
        fontSize: 10,
      );

      final saleRows = _pdfTableRows(
        font: arabicFont,
        headers: [
          'Date / التاريخ',
          'Product / المنتج',
          'Qty / الكمية',
          'Cost / التكلفة',
          'Price / السعر',
          'Profit / الربح',
        ],
        rows: [
          for (final sale in sales)
            [
              formatDate(sale.soldAt),
              sale.productName,
              '${sale.quantity}',
              formatMoney(sale.unitCost),
              formatMoney(sale.unitPrice),
              formatSignedMoney(sale.profit),
            ],
        ],
        fontSize: 9,
      );

      final expenseRows = _pdfTableRows(
        font: arabicFont,
        headers: [
          'Date / التاريخ',
          'Title / العنوان',
          'Amount / المبلغ',
        ],
        rows: [
          for (final expense in expenses)
            [
              formatDate(expense.spentAt),
              expense.title,
              formatMoney(expense.amount),
            ],
        ],
        fontSize: 9,
      );

      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          header: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              _pdfText(
                'FinTrack Sales & Expenses Report / تقرير المبيعات والمصروفات',
                font: arabicFont,
                fontSize: 20,
                align: pw.Alignment.centerRight,
              ),
              _pdfText(
                'Generated ${formatDateTime(DateTime.now())} / '
                'تم التوليد ${formatDateTime(DateTime.now())}',
                font: arabicFont,
                fontSize: 10,
                align: pw.Alignment.centerRight,
                color: PdfColors.grey700,
              ),
              pw.SizedBox(height: 16),
            ],
          ),
          build: (context) => [
            pw.Table(border: tableBorder, children: totalRows),
            pw.SizedBox(height: 24),
            _pdfText(
              'Sales (${sales.length}) / المبيعات (${sales.length})',
              font: arabicFont,
              fontSize: 14,
              align: pw.Alignment.centerRight,
            ),
            pw.SizedBox(height: 8),
            pw.Table(border: tableBorder, children: saleRows),
            pw.SizedBox(height: 24),
            _pdfText(
              'Expenses (${expenses.length}) / المصروفات (${expenses.length})',
              font: arabicFont,
              fontSize: 14,
              align: pw.Alignment.centerRight,
            ),
            pw.SizedBox(height: 8),
            pw.Table(border: tableBorder, children: expenseRows),
          ],
        ),
      );

      final file = File(
        p.join((await _exportDir).path, 'fintrack_report_${_timestamp()}.pdf'),
      );
      return await file.writeAsBytes(await doc.save());
    } finally {
      arabicFont?.dispose();
    }
  }
}
