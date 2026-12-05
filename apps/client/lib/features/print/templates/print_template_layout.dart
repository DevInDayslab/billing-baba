import 'package:billing_baba/features/print/templates/invoice/invoice_pdf_fonts.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:pdf/pdf.dart';

/// Print settings (Settings > Print > Regular) applied to the GST commercial
/// and Modern templates. Same mapping as the server PDFs
/// (api `invoice-artifacts/template-layout.ts`).
class PrintTemplateLayout {
  const PrintTemplateLayout({
    this.landscape = false,
    this.bodyScale = 1,
    this.companyScale = 1,
    this.showCompanyName = true,
    this.showLogo = true,
    this.showAddress = true,
    this.showPhone = true,
    this.showGstin = true,
    this.terms,
  });

  factory PrintTemplateLayout.fromSettings(PrintSettings s) {
    final terms = s.termsAndConditions.trim();
    return PrintTemplateLayout(
      landscape: s.orientation == RegularOrientation.landscape,
      bodyScale: switch (s.invoiceTextSize) {
        PrintTextSize.small => 0.88,
        PrintTextSize.medium => 1,
        PrintTextSize.large => 1.15,
      },
      companyScale: switch (s.companyTextSize) {
        PrintTextSize.small => 0.76,
        PrintTextSize.medium => 0.88,
        PrintTextSize.large => 1,
      },
      showCompanyName: s.printCompanyName,
      showLogo: s.printCompanyLogo,
      showAddress: s.printAddress,
      showPhone: s.printPhone,
      showGstin: s.printGstin,
      terms: s.printTermsAndConditions && terms.isNotEmpty ? terms : null,
    );
  }

  final bool landscape;

  /// Invoice text size: small 0.88, medium 1 (template default), large 1.15.
  final double bodyScale;

  /// Company text size: small 0.76, medium 0.88, large 1 (template default).
  final double companyScale;
  final bool showCompanyName;
  final bool showLogo;
  final bool showAddress;
  final bool showPhone;
  final bool showGstin;

  /// Terms printed under the totals; null when off or empty.
  final String? terms;

  PdfPageFormat get pageFormat =>
      landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;

  /// Runs [render] (which must build and save the PDF) with the text sizes
  /// applied to [InvoicePdfFonts].
  Future<T> apply<T>(Future<T> Function() render) async {
    final previous = (InvoicePdfFonts.textScale, InvoicePdfFonts.companyScale);
    InvoicePdfFonts.textScale = bodyScale;
    InvoicePdfFonts.companyScale = companyScale;
    try {
      return await render();
    } finally {
      InvoicePdfFonts.textScale = previous.$1;
      InvoicePdfFonts.companyScale = previous.$2;
    }
  }
}
