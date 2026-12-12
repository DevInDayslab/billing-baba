import 'dart:io';

import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/features/print/templates/invoice/invoice_pdf_fonts.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:billing_baba/features/settings/services/invoice_pdf_builder.dart';
import 'package:billing_baba/features/settings/utils/thermal_pdf_page_format.dart';
import 'package:flutter_test/flutter_test.dart';

final _business = BusinessProfileModel.fromJson(const {
  'id': 'b1',
  'name': 'Sharma Enterprises',
  'address': 'Shop 14, Laxmi Market, FC Road, Pune, Maharashtra 411004',
  'phone': '9876543210',
  'gstin': '27ABCDE1234F1Z5',
});

InvoiceData _invoice({int lines = 2}) => InvoiceData(
  invoiceNo: 'POS4',
  date: DateTime(2026, 12, 11, 18, 49),
  customerName: 'BRIGHT HOME NEEDS',
  items: [
    for (var i = 0; i < lines; i++)
      InvoiceLineData(
        name: 'AASHIRVAAD ATTA 5KG PREMIUM QUALITY WHOLE WHEAT FLOUR $i',
        qty: 2,
        rate: 275,
        amount: 558.25,
      ),
  ],
  subtotal: 550,
  tax: 8.25,
  total: 558.25,
);

Future<int> _pageCount(
  ThermalPageSize size, {
  required int lines,
  PrintSettings? base,
}) async {
  await InvoicePdfFonts.ensureLoaded();
  final settings = (base ?? const PrintSettings.defaults()).copyWith(
    printerType: PrinterType.thermal,
    thermalPageSize: size,
  );
  final doc = await InvoicePdfBuilder(
    settings: settings,
    business: _business,
    invoice: _invoice(lines: lines),
  ).build();
  final bytes = await doc.save();
  final out = Platform.environment['PDF_OUT'];
  if (out != null) {
    File('${out}_${size.name}_$lines.pdf').writeAsBytesSync(bytes);
  }
  // Every page object in the file is a "/Type /Page" entry.
  return RegExp('/Type\\s*/Page\\b').allMatches(String.fromCharCodes(bytes)).length;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('side margins leave most of the roll width for the bill', () {
    expect(thermalHorizontalMarginMm(), lessThanOrEqualTo(5));
    for (final size in ThermalPageSize.values) {
      final printable =
          thermalRollWidthMm(size) - 2 * thermalHorizontalMarginMm();
      expect(printable, greaterThanOrEqualTo(50), reason: size.name);
    }
  });

  for (final size in ThermalPageSize.values) {
    test('${size.name}: a long bill with wrapped names stays on one slip', () async {
      expect(await _pageCount(size, lines: 12), 1);
    });
  }
}
