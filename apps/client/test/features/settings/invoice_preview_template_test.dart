import 'package:billing_baba/features/print/models/printable_document_kind.dart';
import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/invoice_preview_widget.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final a4 = const PrintSettings.defaults().copyWith(
    printerType: PrinterType.regular,
  );
  final thermal = const PrintSettings.defaults().copyWith(
    printerType: PrinterType.thermal,
  );

  test('the PDF preview is used only for A4 with a non-standard template', () {
    const modern = InvoiceTemplateChoice(id: InvoiceTemplateId.modern);
    expect(previewUsesTemplatePdf(a4, modern), isTrue);
    expect(
      previewUsesTemplatePdf(
        a4,
        const InvoiceTemplateChoice(id: InvoiceTemplateId.commercial),
      ),
      isTrue,
    );
    expect(previewUsesTemplatePdf(a4, const InvoiceTemplateChoice()), isFalse);
    expect(previewUsesTemplatePdf(thermal, modern), isFalse);
  });

  test('the sample invoice carries the preview lines and totals', () {
    final doc = previewDocumentFor(InvoicePreviewData.dummy());
    expect(doc.kind, PrintableDocumentKind.saleInvoice);
    expect(doc.lines.map((l) => l.displayName), ['Product A', 'Product B']);
    expect(doc.lines.first.line.lineTotal, '1000.00');
    expect(doc.totals.totalAmount, '1475.00');
    expect(doc.metadata.isGstFormal, isTrue);
    expect(doc.company.profile.name, 'Demo Business');
  });
}
