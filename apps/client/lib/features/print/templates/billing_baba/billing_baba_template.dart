import 'dart:typed_data';

import 'package:billing_baba/features/print/models/printable_document.dart';
import 'package:billing_baba/features/print/models/printable_document_kind.dart';
import 'package:billing_baba/features/print/models/printable_line_item.dart';
import 'package:billing_baba/features/print/templates/billing_baba/bill_math.dart';
import 'package:billing_baba/features/print/templates/commercial_document_layout_config.dart';
import 'package:billing_baba/features/print/templates/invoice/invoice_pdf_fonts.dart';
import 'package:billing_baba/features/print/templates/invoice/invoice_pdf_widgets.dart';
import 'package:billing_baba/features/print/templates/print_template.dart';
import 'package:billing_baba/features/print/templates/print_template_layout.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Base for the "BillingBaba bills" A4 layouts. The server renders the same
/// three (api `invoice-artifacts/billingbaba-templates.renderer.ts`).
abstract class BillingBabaTemplate implements PrintTemplate {
  BillingBabaTemplate({this.layout = const PrintTemplateLayout()});

  /// Orientation, text sizes, company block and terms from Print settings.
  final PrintTemplateLayout layout;

  static const ink = PdfColors.black;
  static const muted = PdfColor.fromInt(0xFF555555);
  static const rule = PdfColor.fromInt(0xFF333333);
  static const band = PdfColor.fromInt(0xFFEDEDED);

  static final _money = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '',
    decimalDigits: 2,
  );

  @override
  bool supports(PrintableDocumentKind kind) => kind.isCommercial;

  /// The page body, top to bottom.
  List<pw.Widget> content(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
  );

  @override
  Future<Uint8List> render(PrintableDocument document) async {
    await InvoicePdfFonts.ensureLoaded();
    return layout.apply(() {
      final config = CommercialDocumentLayoutConfig.forDocument(document);
      final pdf = pw.Document()
        ..addPage(
          pw.MultiPage(
            maxPages: 100,
            pageTheme: pw.PageTheme(
              pageFormat: layout.pageFormat,
              margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 24),
              buildBackground: (_) =>
                  InvoicePdfWidgets.watermark(document.metadata.status) ??
                  pw.SizedBox(),
            ),
            footer: (context) => pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Powered by Billing Baba', style: t(7, color: muted)),
                  pw.Text(
                    'Page ${context.pageNumber} of ${context.pagesCount}',
                    style: t(7, color: muted),
                  ),
                ],
              ),
            ),
            build: (_) => content(document, config),
          ),
        );
      return pdf.save();
    });
  }

  /// "TAX INVOICE" only when the bill really is a GST invoice.
  String titleFor(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
  ) => config.title == 'TAX INVOICE' && !document.metadata.isGstFormal
      ? 'INVOICE'
      : config.title;

  static pw.TextStyle t(double size, {bool bold = false, PdfColor? color}) =>
      pw.TextStyle(
        font: bold
            ? (InvoicePdfFonts.bold ?? InvoicePdfFonts.regular)
            : InvoicePdfFonts.regular,
        fontSize: InvoicePdfFonts.scaled(size),
        color: color ?? ink,
        fontFallback: [?InvoicePdfFonts.symbols],
      );

  static bool has(String? v) => v != null && v.trim().isNotEmpty;

  /// Indian grouping, two decimals, no symbol.
  static String money(num v) => _money.format(v).trim();

  static String rupees(num v) => '₹ ${money(v)}';

  static String date(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : DateFormat('dd-MMM-yyyy').format(d);
  }

  static String qty(num v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  /// Name plus the serial/batch/expiry line, when set.
  static pw.Widget itemText(PrintableLineItem item, {double size = 9}) {
    final extra = item.description;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(item.displayName, style: t(size, bold: true)),
        if (has(extra) && extra!.trim() != item.displayName.trim())
          pw.Text(extra.trim(), style: t(size - 1.5, color: muted)),
      ],
    );
  }

  static pw.Widget cell(
    pw.Widget child, {
    pw.Alignment align = pw.Alignment.topLeft,
  }) => pw.Container(
    alignment: align,
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: child,
  );

  static pw.Widget text(
    String value, {
    pw.Alignment align = pw.Alignment.topLeft,
    double size = 8.5,
    bool bold = false,
  }) => cell(
    pw.Text(value, style: t(size, bold: bold)),
    align: align,
  );

  static pw.Widget right(
    String value, {
    double size = 8.5,
    bool bold = false,
  }) => text(value, align: pw.Alignment.topRight, size: size, bold: bold);

  /// Signature (and stamp) images above "Authorised Signatory".
  pw.Widget signatory(PrintableDocument document) {
    final images = [
      document.assets.stampBytes,
      document.assets.signatureBytes,
    ].map(image).nonNulls.toList();
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Text(
          'for ${document.company.profile.name}',
          style: t(8.5, bold: true),
        ),
        pw.SizedBox(
          height: 46,
          child: pw.Row(
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              for (final img in images)
                pw.Container(
                  constraints: const pw.BoxConstraints(maxWidth: 90),
                  margin: const pw.EdgeInsets.only(left: 4),
                  child: pw.Image(img, fit: pw.BoxFit.contain),
                ),
            ],
          ),
        ),
        pw.Text('Authorised Signatory', style: t(8)),
      ],
    );
  }

  /// Null for missing or unreadable image bytes.
  static pw.ImageProvider? image(Uint8List? bytes) {
    if (bytes == null || bytes.isEmpty) return null;
    try {
      return pw.MemoryImage(bytes);
    } on Object {
      return null;
    }
  }

  /// Company name and contact lines, honouring the Print settings toggles.
  List<pw.Widget> companyLines(
    PrintableDocument document, {
    double nameSize = 15,
    bool showPan = false,
  }) {
    final c = document.company.profile;
    final pan = BillMath.panFromGstin(c.gstin);
    final location = [
      if (has(c.state)) c.state!.trim(),
      if (has(c.pincode)) c.pincode!.trim(),
    ].join(' - ');
    return [
      if (layout.showCompanyName)
        pw.Text(c.name, style: t(nameSize, bold: true)),
      if (layout.showAddress && has(c.address))
        pw.Text(c.address!.trim(), style: t(8.5)),
      if (layout.showAddress && location.isNotEmpty)
        pw.Text(location, style: t(8.5)),
      if (layout.showPhone && has(c.phone))
        pw.Text('Mobile: ${c.phone!.trim()}', style: t(8.5)),
      if (has(c.email)) pw.Text('E-Mail: ${c.email!.trim()}', style: t(8.5)),
      if (layout.showGstin && has(c.gstin))
        pw.Text('GSTIN: ${c.gstin!.trim()}', style: t(8.5, bold: true)),
      if (showPan && layout.showGstin && pan != null)
        pw.Text('PAN: $pan', style: t(8.5)),
    ];
  }

  /// The customer or supplier block.
  List<pw.Widget> partyLines(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
  ) {
    final p = document.party?.dto;
    if (p == null) {
      return [pw.Text(config.emptyPartyLabel, style: t(9.5, bold: true))];
    }
    return [
      pw.Text(p.name, style: t(9.5, bold: true)),
      if (has(p.gstin)) pw.Text('GSTIN: ${p.gstin}', style: t(8.5)),
      if (has(p.state)) pw.Text('State: ${p.state}', style: t(8.5)),
      if (has(p.mobile)) pw.Text('Mobile: ${p.mobile}', style: t(8.5)),
      if (has(p.email)) pw.Text('E-Mail: ${p.email}', style: t(8.5)),
    ];
  }
}
