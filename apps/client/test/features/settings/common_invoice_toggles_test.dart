import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/common_invoice_toggles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, {required bool showBankDetails}) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CommonInvoiceToggles(
              settings: const PrintSettings.defaults(),
              onUpdate: (_) {},
              showBankDetails: showBankDetails,
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('bank details toggle is shown for the standard layout', (
    tester,
  ) async {
    await _pump(tester, showBankDetails: true);
    expect(find.text('Print Bank Details'), findsOneWidget);
  });

  testWidgets('bank details toggle is hidden when the template cannot print it', (
    tester,
  ) async {
    await _pump(tester, showBankDetails: false);
    expect(find.text('Print Bank Details'), findsNothing);
    expect(find.text('Print GSTIN'), findsOneWidget);
  });
}
