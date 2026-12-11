import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/pos/application/pos_receipt_printer.dart';
import 'package:billing_baba/features/pos/models/pos_sale.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/pos_sale_completed_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePrinter implements PosReceiptPrinter {
  _FakePrinter({this.failPrint = false});

  final bool failPrint;
  final printed = <String>[];
  final saved = <String>[];

  @override
  Future<void> print({
    required BuildContext context,
    required PosSale sale,
    required WidgetRef ref,
  }) async {
    if (failPrint) throw StateError('no printer');
    printed.add(sale.docNumber);
  }

  @override
  Future<String?> savePdf({
    required PosSale sale,
    required WidgetRef ref,
  }) async {
    saved.add(sale.docNumber);
    return 'C:/bills/${sale.docNumber}.pdf';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _sale = PosSale(
  id: 's1',
  docNumber: 'POS3',
  completedAt: DateTime(2026, 12, 12, 10, 30),
  totalAmount: 100,
  taxAmount: 18,
  finalAmount: 118,
  itemCount: 1,
);

Future<_FakePrinter> _openDialog(
  WidgetTester tester, {
  bool failPrint = false,
}) async {
  final printer = _FakePrinter(failPrint: failPrint);
  await tester.binding.setSurfaceSize(const Size(1200, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        posReceiptPrinterProvider.overrideWithValue(
          printer as PosReceiptPrinter,
        ),
        sidebarBusinessProvider.overrideWithValue(
          const SidebarBusiness(name: 'Test Store', seed: 'T'),
        ),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => PosSaleCompletedDialog.show(context, _sale),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return printer;
}

void main() {
  testWidgets('shows the completed bill with print, save and share', (
    tester,
  ) async {
    await _openDialog(tester);

    expect(find.text('Sale POS3 completed'), findsOneWidget);
    expect(find.text('Test Store'), findsOneWidget);
    expect(find.byKey(PosSaleCompletedDialog.printButtonKey), findsOneWidget);
    expect(find.text('Save PDF'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('New sale'), findsOneWidget);
  });

  testWidgets('Print sends the bill to the printer and closes the preview', (
    tester,
  ) async {
    final printer = await _openDialog(tester);

    await tester.tap(find.byKey(PosSaleCompletedDialog.printButtonKey));
    await tester.pumpAndSettle();

    expect(printer.printed, ['POS3']);
    expect(find.text('Sale POS3 completed'), findsNothing);
  });

  testWidgets('a printing failure keeps the preview open with the reason', (
    tester,
  ) async {
    final printer = await _openDialog(tester, failPrint: true);

    await tester.tap(find.byKey(PosSaleCompletedDialog.printButtonKey));
    await tester.pumpAndSettle();

    expect(printer.printed, isEmpty);
    expect(find.text('Sale POS3 completed'), findsOneWidget);
  });

  testWidgets('Save PDF reports where the file went and stays open', (
    tester,
  ) async {
    final printer = await _openDialog(tester);

    await tester.tap(find.text('Save PDF'));
    await tester.pumpAndSettle();

    expect(printer.saved, ['POS3']);
    expect(find.text('Saved to C:/bills/POS3.pdf'), findsOneWidget);
    expect(find.text('Sale POS3 completed'), findsOneWidget);
  });

  testWidgets('New sale closes the preview without printing', (tester) async {
    final printer = await _openDialog(tester);

    await tester.tap(find.text('New sale'));
    await tester.pumpAndSettle();

    expect(printer.printed, isEmpty);
    expect(find.text('Sale POS3 completed'), findsNothing);
  });
}
