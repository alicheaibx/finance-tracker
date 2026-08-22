import 'package:finance_tracker/data/app_database.dart';
import 'package:finance_tracker/data/sale_repository.dart';
import 'package:finance_tracker/models/sale_record.dart';
import 'package:finance_tracker/state/finance_controller.dart';
import 'package:finance_tracker/theme.dart';
import 'package:finance_tracker/ui/home_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late SaleRepository repository;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => AppDatabase.createSchema(db),
      ),
    );
    AppDatabase.instance.overrideForTesting(db);
    repository = SaleRepository();
  });

  tearDown(() => db.close());

  Widget wrap(FinanceController controller) => ChangeNotifierProvider.value(
    value: controller,
    child: MaterialApp(
      theme: AppTheme.of(Brightness.light),
      home: const HomeShell(),
    ),
  );

  /// Seeds and loads through real (non-fake) async so the sqflite futures can
  /// complete, then pumps the fully populated widget tree.
  Future<void> pumpLoaded(
    WidgetTester tester, {
    List<SaleRecord> seed = const [],
  }) async {
    final controller = FinanceController(repository: repository);
    await tester.runAsync(() async {
      for (final record in seed) {
        await repository.addSale(record);
      }
      await controller.load();
    });
    await tester.pumpWidget(wrap(controller));
    await tester.pump();
  }

  SaleRecord sale({
    required String name,
    int quantity = 1,
    required double cost,
    required double price,
  }) => SaleRecord(
    productName: name,
    quantity: quantity,
    unitCost: cost,
    unitPrice: price,
    soldAt: DateTime.now(),
  );

  testWidgets('dashboard shows total profit for stored records', (
    tester,
  ) async {
    await pumpLoaded(
      tester,
      seed: [sale(name: 'Coffee', quantity: 2, cost: 10, price: 25)],
    );

    expect(find.text('Total profit (all time)'), findsOneWidget);
    expect(find.text('\$30.00'), findsWidgets); // (25 - 10) * 2
  });

  testWidgets('records tab lists the sale and its loss', (tester) async {
    await pumpLoaded(
      tester,
      seed: [sale(name: 'Gadget', cost: 40, price: 30)],
    );
    await tester.tap(find.text('Records'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Gadget'), findsOneWidget);
    expect(find.text('-\$10.00'), findsWidgets);
  });

  testWidgets('empty state invites the first record', (tester) async {
    await pumpLoaded(tester);

    expect(find.text('Add record'), findsOneWidget);
    expect(find.text('\$0.00'), findsWidgets);
  });
}
