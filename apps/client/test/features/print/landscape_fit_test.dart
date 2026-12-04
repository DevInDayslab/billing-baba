import 'dart:typed_data';

import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/features/print/models/print_request.dart';
import 'package:billing_baba/features/print/models/printable_assets.dart';
import 'package:billing_baba/features/print/models/printable_company.dart';
import 'package:billing_baba/features/print/models/printable_document.dart';
import 'package:billing_baba/features/print/models/printable_document_kind.dart';
import 'package:billing_baba/features/print/models/printable_line_item.dart';
import 'package:billing_baba/features/print/models/printable_metadata.dart';
import 'package:billing_baba/features/print/models/printable_tax_summary.dart';
import 'package:billing_baba/features/print/models/printable_totals.dart';
import 'package:billing_baba/features/print/templates/a4_commercial_document_template.dart';
import 'package:billing_baba/features/print/templates/a4_modern_document_template.dart';
import 'package:billing_baba/features/print/templates/print_template_layout.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:flutter_test/flutter_test.dart';

SalesDocumentLineDto _line(int i) => SalesDocumentLineDto(
  id: 'l$i',
  itemId: 'item-$i',
  quantity: '1',
  unit: 'pcs',
  unitPrice: '68000',
  discountAmount: '0',
  taxType: 'gst',
  taxRate: '18',
  cgstAmount: '6120',
  sgstAmount: '6120',
  igstAmount: '0',
  lineTotal: '80240',
  sortOrder: i,
);

PrintableDocument _doc({int lines = 1}) => PrintableDocument(
  kind: PrintableDocumentKind.saleInvoice,
  request: const PrintRequest.saleInvoice('inv-1'),
  company: const PrintableCompany(
    profile: BusinessProfileModel(
      id: 'b',
      name: 'Devindays Technologies',
      address: 'Shop 12, Main Market, Karol Bagh, New Delhi',
      gstin: '07ABCDE1234F1Z5',
      phone: '9315735371',
    ),
  ),
  lines: [for (var i = 0; i < lines; i++) PrintableLineItem(line: _line(i))],
  metadata: const PrintableMetadata(
    documentNumber: 'INV-12',
    documentSeries: 'INV',
    documentDate: '2026-12-04',
    status: 'finalized',
    notes: 'Thank you for your business',
    isGstFormal: true,
  ),
  totals: const PrintableTotals(
    subtotal: '68000',
    discountTotal: '0',
    taxAmount: '12240',
    totalAmount: '80240',
  ),
  taxSummary: PrintableTaxSummary.zero,
  assets: const PrintableAssets(),
);

/// The screenshot case: landscape, invoice text L, company text S, terms on.
final _landscape = PrintTemplateLayout.fromSettings(
  const PrintSettings.defaults().copyWith(
    printerType: PrinterType.regular,
    orientation: RegularOrientation.landscape,
    invoiceTextSize: PrintTextSize.large,
    companyTextSize: PrintTextSize.small,
  ),
);

int _pages(Uint8List bytes) => RegExp(
  r'/Type\s*/Page(?![s\w])',
).allMatches(String.fromCharCodes(bytes)).length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('GST commercial landscape fits a short bill on one page', () async {
    final bytes = await A4CommercialDocumentTemplate(
      layout: _landscape,
    ).render(_doc());
    expect(_pages(bytes), 1);
  });

  test('GST commercial landscape still flows long bills over pages', () async {
    final bytes = await A4CommercialDocumentTemplate(
      layout: _landscape,
    ).render(_doc(lines: 30));
    expect(_pages(bytes), greaterThan(1));
  });

  test('Modern centres a one-page landscape bill vertically', () {
    expect(A4ModernDocumentTemplate.centresOnPage(_landscape, 1), isTrue);
    expect(A4ModernDocumentTemplate.centresOnPage(_landscape, 2), isFalse);
    expect(
      A4ModernDocumentTemplate.centresOnPage(const PrintTemplateLayout(), 1),
      isFalse,
    );
  });

  test('Modern landscape keeps the closing beside the totals', () async {
    // Notes, terms and the signature sit next to the totals, which leaves
    // room to centre the bill and fits a few more lines on the page.
    final bytes = await A4ModernDocumentTemplate(
      layout: _landscape,
    ).render(_doc(lines: 5));
    expect(_pages(bytes), 1);
  });

  test('Modern landscape renders one page for a short bill', () async {
    final short = await A4ModernDocumentTemplate(
      layout: _landscape,
    ).render(_doc());
    expect(_pages(short), 1);
    final long = await A4ModernDocumentTemplate(
      layout: _landscape,
    ).render(_doc(lines: 30));
    expect(_pages(long), greaterThan(1));
  });
}
