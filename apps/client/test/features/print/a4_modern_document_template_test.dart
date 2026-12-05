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
import 'package:billing_baba/features/print/templates/a4_modern_document_template.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:flutter_test/flutter_test.dart';

SalesDocumentLineDto _line(int i, {String? batch, String? exp}) =>
    SalesDocumentLineDto(
      id: 'l$i',
      itemId: 'item-$i',
      quantity: '2',
      unit: 'pcs',
      unitPrice: '50',
      discountAmount: i.isEven ? '5' : '0',
      taxType: 'gst',
      taxRate: '18',
      cgstAmount: '9',
      sgstAmount: '9',
      igstAmount: '0',
      lineTotal: '118',
      sortOrder: i,
      batchNo: batch,
      expDate: exp,
    );

PrintableDocument _doc({int lines = 3, String status = 'finalized'}) =>
    PrintableDocument(
      kind: PrintableDocumentKind.saleInvoice,
      request: const PrintRequest.saleInvoice('inv-1'),
      company: const PrintableCompany(
        profile: BusinessProfileModel(
          id: 'b',
          name: 'Demo Medical Store',
          address: '12 Main Market',
          gstin: '07AAAAA0000A1Z5',
          phone: '9811111111',
        ),
      ),
      lines: [
        for (var i = 0; i < lines; i++)
          PrintableLineItem(
            line: _line(i, batch: 'B$i', exp: '2027-03'),
          ),
      ],
      metadata: PrintableMetadata(
        documentNumber: 'INV-7',
        documentSeries: 'INV',
        documentDate: '2026-12-04',
        status: status,
        notes: 'Thank you',
        isGstFormal: true,
      ),
      totals: const PrintableTotals(
        subtotal: '100',
        discountTotal: '5',
        taxAmount: '18',
        totalAmount: '113',
        paidAmount: '13',
        balanceDue: '100',
      ),
      taxSummary: PrintableTaxSummary.zero,
      assets: const PrintableAssets(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('line details join the set fields in the server order', () {
    final item = PrintableLineItem(
      line: _line(1, batch: 'B7', exp: '2027-03'),
    );
    expect(item.details, 'Batch: B7 · Exp: 2027-03');
    expect(PrintableLineItem(line: _line(2)).details, isNull);
  });

  test(
    'the line description used by the other A4 prints carries the details',
    () {
      final item = PrintableLineItem(
        line: _line(1, batch: 'B7', exp: '2027-03'),
      );
      expect(item.description, 'Batch: B7 · Exp: 2027-03');
    },
  );

  test('renders a long invoice on several pages', () async {
    final bytes = await A4ModernDocumentTemplate(
      accentHex: '#0f766e',
    ).render(_doc(lines: 35));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    final pages = RegExp(r'/Type\s*/Page[^s]').allMatches(
      String.fromCharCodes(bytes),
    );
    expect(pages.length, greaterThan(1));
  });

  test('renders a cancelled document and an invalid accent', () async {
    final bytes = await A4ModernDocumentTemplate(
      accentHex: 'nope',
    ).render(_doc(status: 'cancelled'));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
