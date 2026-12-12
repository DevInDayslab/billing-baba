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
import 'package:billing_baba/features/print/templates/billing_baba/bill_math.dart';
import 'package:billing_baba/features/print/templates/billing_baba/billing_baba_template.dart';
import 'package:billing_baba/features/print/templates/billing_baba/classic_tax_invoice_template.dart';
import 'package:billing_baba/features/print/templates/billing_baba/photo_quotation_template.dart';
import 'package:billing_baba/features/print/templates/billing_baba/retail_gst_bill_template.dart';
import 'package:billing_baba/features/print/templates/print_template_layout.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:flutter_test/flutter_test.dart';

PrintableLineItem _line(int i, {bool inclusive = false}) => PrintableLineItem(
  line: SalesDocumentLineDto(
    id: 'l$i',
    itemId: 'item-$i',
    quantity: '2',
    unit: 'pcs',
    unitPrice: inclusive ? '59' : '50',
    discountAmount: '0',
    taxType: 'gst',
    taxRate: '18',
    cgstAmount: '9',
    sgstAmount: '9',
    igstAmount: '0',
    lineTotal: '118',
    sortOrder: i,
  ),
);

PrintableDocument _doc(
  PrintableDocumentKind kind, {
  int lines = 3,
  bool challanPricing = true,
}) => PrintableDocument(
  kind: kind,
  request: const PrintRequest.saleInvoice('inv-1'),
  company: const PrintableCompany(
    profile: BusinessProfileModel(
      id: 'b',
      name: 'Demo Store',
      address: '12 Main Market',
      gstin: '07AAAAA0000A1Z5',
      phone: '9811111111',
      upiId: 'demo@upi',
    ),
  ),
  lines: [for (var i = 0; i < lines; i++) _line(i)],
  metadata: const PrintableMetadata(
    documentNumber: 'INV-7',
    documentSeries: 'INV',
    documentDate: '2026-12-04',
    status: 'finalized',
    notes: 'Thank you',
    isGstFormal: true,
  ),
  totals: const PrintableTotals(
    subtotal: '300',
    discountTotal: '0',
    taxAmount: '54',
    totalAmount: '354',
    paidAmount: '54',
    balanceDue: '300',
  ),
  taxSummary: PrintableTaxSummary.zero,
  assets: const PrintableAssets(),
  deliveryChallanShowPricing: challanPricing,
);

List<BillingBabaTemplate> _templates([
  PrintTemplateLayout layout = const PrintTemplateLayout(terms: 'No returns'),
]) => [
  ClassicTaxInvoiceTemplate(layout: layout),
  PhotoQuotationTemplate(layout: layout),
  RetailGstBillTemplate(layout: layout),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every commercial kind renders in all three layouts', () async {
    for (final kind in PrintableDocumentKind.values.where(
      (k) => k.isCommercial,
    )) {
      for (final template in _templates()) {
        final bytes = await template.render(_doc(kind));
        expect(
          String.fromCharCodes(bytes.take(4)),
          '%PDF',
          reason: '${template.id} ${kind.name}',
        );
      }
    }
  });

  test('long bills, landscape and unpriced challans render', () async {
    for (final template in [
      ..._templates(),
      ..._templates(const PrintTemplateLayout(landscape: true)),
    ]) {
      await template.render(
        _doc(PrintableDocumentKind.saleInvoice, lines: 60),
      );
      await template.render(
        _doc(PrintableDocumentKind.deliveryChallan, challanPricing: false),
      );
    }
  });

  test('pre-tax rate is the same for inclusive and added-on tax', () {
    final added = BillLine(_line(1));
    final inside = BillLine(_line(1, inclusive: true));
    expect(added.preTaxRate, 50);
    expect(inside.preTaxRate, 50);
    expect(added.taxOnTop, isTrue);
    expect(inside.taxOnTop, isFalse);
  });

  test('tax rows group by HSN and rate', () {
    final rows = BillMath.taxRows(BillMath.lines([_line(1), _line(2)]));
    expect(rows.single.taxable, 200);
    expect(rows.single.tax, 36);
  });

  test('PAN comes out of the GSTIN', () {
    expect(BillMath.panFromGstin('07AAAAA0000A1Z5'), 'AAAAA0000A');
    expect(BillMath.panFromGstin(null), isNull);
  });

  test('UPI link asks for the balance due on invoices only', () {
    final link = RetailGstBillTemplate.upiLink(
      _doc(PrintableDocumentKind.saleInvoice),
    );
    expect(link, contains('am=300.00'));
    expect(
      RetailGstBillTemplate.upiLink(_doc(PrintableDocumentKind.estimate)),
      isNull,
    );
  });

  test('received and balance come from the invoice payment totals', () {
    expect(
      RetailGstBillTemplate.payment(_doc(PrintableDocumentKind.saleInvoice)),
      (54, 300),
    );
    expect(
      RetailGstBillTemplate.payment(_doc(PrintableDocumentKind.estimate)),
      (null, null),
    );
  });
}
