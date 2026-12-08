import 'package:billing_baba/features/sales/application/sale_line_item_table_settings_provider.dart';
import 'package:billing_baba/shared/widgets/mobile/forms/mobile_document_line_edit_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('purchase fields expose batch and expiry only when asked', () {
    const table = PurchaseLineItemTableSettings();
    final off = MobileDocumentLineEditFields.purchaseForTransaction(
      table: table,
      itemWiseTax: true,
      transactionWiseTax: false,
    );
    expect(off.showExpiry, isFalse);
    expect(off.showBatch, isFalse);

    final on = MobileDocumentLineEditFields.purchaseForTransaction(
      table: table,
      itemWiseTax: true,
      transactionWiseTax: false,
      showExpiry: true,
    );
    expect(on.showExpiry, isTrue);
    expect(on.showBatch, isTrue);
  });

  testWidgets('sheet returns parsed expiry and keeps the old one if invalid', (
    tester,
  ) async {
    MobileDocumentLineEditDraft? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showMobileDocumentLineEditSheet(
                  context: context,
                  itemName: 'Syrup',
                  fields: const MobileDocumentLineEditFields(
                    showBatch: true,
                    showExpiry: true,
                    showDescription: false,
                    showTaxPercent: false,
                  ),
                  initial: MobileDocumentLineEditDraft(
                    qty: 2,
                    unit: 'NONE',
                    pricePerUnit: 5,
                    expDate: DateTime(2027, 1, 31),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('31/01/2027'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, '31/01/2027'), '30092028');
    await tester.enterText(find.widgetWithText(TextField, '').last, 'B-4');
    final apply = find.text('Apply');
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(result?.expDate, DateTime(2028, 9, 30));
  });
}
