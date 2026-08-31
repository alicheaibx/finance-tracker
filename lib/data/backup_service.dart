import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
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

  /// Load the Arabic/Latin font used for PDF generation. The PDF package's
  /// built-in Arabic shaping is enabled by the `use_arabic` compile-time
  /// define and renders correctly when `textDirection: rtl` is used.
  Future<pw.Font?> _loadArabicFont() async {
    try {
      final fontData = await rootBundle.load('assets/fonts/arabic.ttf');
      return pw.Font.ttf(fontData);
    } catch (e) {
      // Font not available in tests; fall back to default font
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

  /// Renders a sales and expenses report to a timestamped `.pdf` file and
  /// returns it, ready to share or print.
  ///
  /// Optionally filter by date range using [start] and [end].
  /// Arabic text is rendered right-to-left and joined by the `pdf` package
  /// when the app is built with `--dart-define=use_arabic=true`.
  Future<File> exportPdfReport({DateTime? start, DateTime? end}) async {
    final arabicFont = await _loadArabicFont();
    final salesTotals = await _repository.totals(start: start, end: end);
    final expensesTotal = await _expenseRepository.totalExpenses(
      start: start,
      end: end,
    );
    final totals = salesTotals.copyWith(expenses: expensesTotal);
    final sales = await _repository.sales(start: start, end: end);
    final expenses = await _expenseRepository.expenses(start: start, end: end);
    final doc = pw.Document();

    const textDir = pw.TextDirection.rtl;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: textDir,
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              'FinTrack Sales & Expenses Report / تقرير المبيعات والمصروفات',
              textAlign: pw.TextAlign.right,
              textDirection: textDir,
              style: pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
                font: arabicFont,
              ),
            ),
            pw.Text(
              'Generated ${formatDateTime(DateTime.now())} / '
              'تم التوليد ${formatDateTime(DateTime.now())}',
              textAlign: pw.TextAlign.right,
              textDirection: textDir,
              style: pw.TextStyle(
                fontSize: 10,
                color: PdfColors.grey700,
                font: arabicFont,
              ),
            ),
            pw.SizedBox(height: 16),
          ],
        ),
        build: (context) => [
          pw.TableHelper.fromTextArray(
            headers: [
              'Sales / المبيعات',
              'Costs / التكاليف',
              'Expenses / المصروفات',
              'Profit / الربح',
              'Margin / الهامش',
            ],
            data: [
              [
                formatMoney(totals.revenue),
                formatMoney(totals.cost),
                formatMoney(totals.expenses),
                formatMoney(totals.profit),
                formatPercent(totals.margin),
              ],
            ],
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              font: arabicFont,
            ),
            cellStyle: pw.TextStyle(font: arabicFont),
            cellAlignment: pw.Alignment.centerRight,
            headerDirection: textDir,
            tableDirection: textDir,
          ),
          pw.SizedBox(height: 24),
          pw.Text(
            'Sales (${sales.length}) / المبيعات (${sales.length})',
            textAlign: pw.TextAlign.right,
            textDirection: textDir,
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              font: arabicFont,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: [
              'Date / التاريخ',
              'Product / المنتج',
              'Qty / الكمية',
              'Cost / التكلفة',
              'Price / السعر',
              'Profit / الربح',
            ],
            data: [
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
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              font: arabicFont,
            ),
            cellStyle: pw.TextStyle(fontSize: 9, font: arabicFont),
            cellAlignment: pw.Alignment.centerRight,
            headerDirection: textDir,
            tableDirection: textDir,
          ),
          pw.SizedBox(height: 24),
          pw.Text(
            'Expenses (${expenses.length}) / المصروفات (${expenses.length})',
            textAlign: pw.TextAlign.right,
            textDirection: textDir,
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              font: arabicFont,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: [
              'Date / التاريخ',
              'Title / العنوان',
              'Amount / المبلغ',
            ],
            data: [
              for (final expense in expenses)
                [
                  formatDate(expense.spentAt),
                  expense.title,
                  formatMoney(expense.amount),
                ],
            ],
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              font: arabicFont,
            ),
            cellStyle: pw.TextStyle(fontSize: 9, font: arabicFont),
            cellAlignment: pw.Alignment.centerRight,
            headerDirection: textDir,
            tableDirection: textDir,
          ),
        ],
      ),
    );

    final file = File(
      p.join((await _exportDir).path, 'fintrack_report_${_timestamp()}.pdf'),
    );
    return file.writeAsBytes(await doc.save());
  }
}
