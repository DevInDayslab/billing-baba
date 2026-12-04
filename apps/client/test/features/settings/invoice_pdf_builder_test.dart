import 'dart:io';

import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/features/print/templates/invoice/invoice_pdf_fonts.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:billing_baba/features/settings/services/invoice_pdf_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final invoice = InvoiceData(
    invoiceNo: 'INV12',
    date: DateTime(2026, 11, 30),
    customerName: 'Veer Singh',
    items: const [
      InvoiceLineData(
        name: 'Mobile App Updation - AI & Offline Capabilities',
        qty: 1,
        rate: 68000,
        amount: 68000,
      ),
      InvoiceLineData(name: 'Steel Pipe', qty: 10, rate: 500, amount: 5000),
    ],
    subtotal: 73000,
    tax: 0,
    total: 73000,
    title: 'QUOTATION',
  );

  test('a line with details prints them under the item name', () {
    const withDetails = InvoiceLineData(
      name: 'Paracetamol',
      details: 'Batch: B7 · Exp: 2027-03',
      qty: 2,
      rate: 50,
      amount: 100,
    );
    expect(withDetails.printName, 'Paracetamol\nBatch: B7 · Exp: 2027-03');
    expect(invoice.items.last.printName, 'Steel Pipe');
  });

  test('regular A4 invoice builds with the improved layout', () async {
    await InvoicePdfFonts.ensureLoaded();
    final settings = const PrintSettings.defaults().copyWith(
      printerType: PrinterType.regular,
    );
    final doc = await InvoicePdfBuilder(
      settings: settings,
      business: BusinessProfileModel.fromJson(const {
        'id': 'b1',
        'name': 'Devindays Technologies',
        'address': 'Shop 12, Main Market, Karol Bagh, New Delhi',
        'phone': '9315735371',
        'gstin': '07ABCDE1234F1Z5',
      }),
      invoice: invoice,
    ).build();
    final bytes = await doc.save();
    expect(bytes.length, greaterThan(2000));
    final out = Platform.environment['PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });
}
