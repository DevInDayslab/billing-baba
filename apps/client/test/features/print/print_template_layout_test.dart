import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/features/print/models/print_request.dart';
import 'package:billing_baba/features/print/models/printable_assets.dart';
import 'package:billing_baba/features/print/models/printable_company.dart';
import 'package:billing_baba/features/print/models/printable_document.dart';
import 'package:billing_baba/features/print/models/printable_document_kind.dart';
import 'package:billing_baba/features/print/models/printable_metadata.dart';
import 'package:billing_baba/features/print/models/printable_tax_summary.dart';
import 'package:billing_baba/features/print/models/printable_totals.dart';
import 'package:billing_baba/features/print/templates/a4_commercial_document_template.dart';
import 'package:billing_baba/features/print/templates/a4_modern_document_template.dart';
import 'package:billing_baba/features/print/templates/invoice/invoice_pdf_fonts.dart';
import 'package:billing_baba/features/print/templates/print_template_layout.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:flutter_test/flutter_test.dart';

const _doc = PrintableDocument(
  kind: PrintableDocumentKind.saleInvoice,
  request: PrintRequest.saleInvoice('i'),
  company: PrintableCompany(
    profile: BusinessProfileModel(id: 'b', name: 'Zylo Hardware'),
  ),
  metadata: PrintableMetadata(
    documentNumber: 'INV1',
    documentSeries: 'INV',
    documentDate: '2026-12-04',
    status: 'finalized',
  ),
  totals: PrintableTotals(
    subtotal: '0',
    discountTotal: '0',
    taxAmount: '0',
    totalAmount: '0',
  ),
  taxSummary: PrintableTaxSummary.zero,
  assets: PrintableAssets(),
);

final _custom = PrintTemplateLayout.fromSettings(
  const PrintSettings.defaults().copyWith(
    printerType: PrinterType.regular,
    orientation: RegularOrientation.landscape,
    invoiceTextSize: PrintTextSize.large,
    companyTextSize: PrintTextSize.small,
    printCompanyName: false,
    printTermsAndConditions: false,
  ),
);

bool _isLandscape(List<int> bytes) =>
    RegExp(r'/MediaBox\s*\[\s*0\s+0\s+841').hasMatch(
      String.fromCharCodes(bytes),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('defaults keep the templates as they are', () {
    final d = PrintTemplateLayout.fromSettings(const PrintSettings.defaults());
    expect(d.landscape, isFalse);
    expect(d.bodyScale, 1);
    expect(d.companyScale, 1);
    expect(d.showCompanyName, isTrue);
    expect(d.terms, isNotNull);
  });

  test('sizes, orientation and toggles come from Print settings', () {
    expect(_custom.landscape, isTrue);
    expect(_custom.bodyScale, 1.15);
    expect(_custom.companyScale, 0.76);
    expect(_custom.showCompanyName, isFalse);
    expect(_custom.terms, isNull);
    expect(_custom.pageFormat.width, greaterThan(_custom.pageFormat.height));
  });

  test('text is scaled only while a document is rendered', () async {
    await InvoicePdfFonts.ensureLoaded();
    final inside = await _custom.apply(() async {
      return (
        InvoicePdfFonts.style(fontSize: 10).fontSize,
        InvoicePdfFonts.asCompany(
          () => InvoicePdfFonts.style(fontSize: 10).fontSize,
        ),
      );
    });
    expect(inside.$1, closeTo(11.5, 0.001));
    expect(inside.$2, closeTo(7.6, 0.001));
    expect(InvoicePdfFonts.style(fontSize: 10).fontSize, 10);
  });

  test('GST commercial and Modern print landscape when chosen', () async {
    expect(
      _isLandscape(
        await A4CommercialDocumentTemplate(layout: _custom).render(_doc),
      ),
      isTrue,
    );
    expect(
      _isLandscape(
        await A4ModernDocumentTemplate(layout: _custom).render(_doc),
      ),
      isTrue,
    );
    expect(
      _isLandscape(await A4CommercialDocumentTemplate().render(_doc)),
      isFalse,
    );
  });
}
