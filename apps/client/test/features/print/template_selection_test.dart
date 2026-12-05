import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/features/print/application/print_template_selector.dart';
import 'package:billing_baba/features/print/models/print_request.dart';
import 'package:billing_baba/features/print/models/printable_assets.dart';
import 'package:billing_baba/features/print/models/printable_company.dart';
import 'package:billing_baba/features/print/models/printable_document.dart';
import 'package:billing_baba/features/print/models/printable_document_kind.dart';
import 'package:billing_baba/features/print/models/printable_line_item.dart';
import 'package:billing_baba/features/print/models/printable_metadata.dart';
import 'package:billing_baba/features/print/models/printable_tax_summary.dart';
import 'package:billing_baba/features/print/models/printable_totals.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:flutter_test/flutter_test.dart';

PrintableDocument _doc(
  PrintableDocumentKind kind, {
  bool withLines = true,
  bool challanPricing = true,
}) => PrintableDocument(
  kind: kind,
  request: const PrintRequest.saleInvoice('d-1'),
  company: const PrintableCompany(
    profile: BusinessProfileModel(id: 'b', name: 'Demo'),
  ),
  lines: withLines
      ? const [
          PrintableLineItem(
            line: SalesDocumentLineDto(
              id: 'l',
              itemId: 'i',
              quantity: '1',
              unit: 'pcs',
              unitPrice: '10',
              discountAmount: '0',
              taxType: 'none',
              taxRate: '0',
              cgstAmount: '0',
              sgstAmount: '0',
              igstAmount: '0',
              lineTotal: '10',
              sortOrder: 0,
            ),
          ),
        ]
      : const [],
  metadata: const PrintableMetadata(
    documentNumber: 'X1',
    documentSeries: 'X',
    documentDate: '2026-12-04',
    status: 'finalized',
  ),
  totals: const PrintableTotals(
    subtotal: '10',
    discountTotal: '0',
    taxAmount: '0',
    totalAmount: '10',
  ),
  taxSummary: PrintableTaxSummary.zero,
  assets: const PrintableAssets(),
  deliveryChallanShowPricing: challanPricing,
);

const _regular = PrintSettings.defaults();
final PrintSettings _a4 = _regular.copyWith(printerType: PrinterType.regular);
final PrintSettings _thermal = _regular.copyWith(
  printerType: PrinterType.thermal,
);

const _standard = InvoiceTemplateChoice();
const _commercial = InvoiceTemplateChoice(id: InvoiceTemplateId.commercial);
const _modern = InvoiceTemplateChoice(id: InvoiceTemplateId.modern);

void main() {
  final invoice = _doc(PrintableDocumentKind.saleInvoice);

  test('a thermal printer keeps the app layout for every template', () {
    for (final c in [_standard, _commercial, _modern]) {
      expect(
        PrintTemplateSelector.select(invoice, _thermal, c),
        PrintPath.appLayout,
      );
    }
  });

  test('on A4 the chosen template is used', () {
    expect(
      PrintTemplateSelector.select(invoice, _a4, _standard),
      PrintPath.appLayout,
    );
    expect(
      PrintTemplateSelector.select(invoice, _a4, _commercial),
      PrintPath.commercial,
    );
    expect(
      PrintTemplateSelector.select(invoice, _a4, _modern),
      PrintPath.modern,
    );
  });

  test('a challan without prices always uses the commercial layout', () {
    final challan = _doc(
      PrintableDocumentKind.deliveryChallan,
      challanPricing: false,
    );
    for (final c in [_standard, _modern]) {
      expect(
        PrintTemplateSelector.select(challan, _a4, c),
        PrintPath.registry,
      );
    }
  });

  test('vouchers and empty documents use their own templates', () {
    expect(
      PrintTemplateSelector.select(
        _doc(PrintableDocumentKind.paymentIn, withLines: false),
        _a4,
        _modern,
      ),
      PrintPath.registry,
    );
  });
}
