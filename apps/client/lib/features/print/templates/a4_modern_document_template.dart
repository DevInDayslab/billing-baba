import 'dart:async';
import 'dart:typed_data';

import 'package:billing_baba/features/print/application/print_amount_words.dart';
import 'package:billing_baba/features/print/models/printable_document.dart';
import 'package:billing_baba/features/print/models/printable_document_kind.dart';
import 'package:billing_baba/features/print/models/printable_line_item.dart';
import 'package:billing_baba/features/print/templates/commercial_document_layout_config.dart';
import 'package:billing_baba/features/print/templates/invoice/invoice_pdf_fonts.dart';
import 'package:billing_baba/features/print/templates/invoice/invoice_pdf_widgets.dart';
import 'package:billing_baba/features/print/templates/print_template.dart';
import 'package:billing_baba/features/print/templates/print_template_layout.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

final _money = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);
final _date = DateFormat('dd MMM yyyy');
final _hex = RegExp(r'^#[0-9a-fA-F]{6}$');

const _ink = PdfColor.fromInt(0xFF0F172A);
const _muted = PdfColor.fromInt(0xFF64748B);
const _line = PdfColor.fromInt(0xFFE2E8F0);
const _body = PdfColor.fromInt(0xFF334155);

/// Zone key set while rendering for the on-screen settings preview.
const _previewContrastKey = #a4ModernPreviewContrast;

/// The "Modern" A4 layout: same design as the server's Modern PDF
/// (`invoice-document.pdf-renderer.ts`), with the owner's accent colour.
class A4ModernDocumentTemplate implements PrintTemplate {
  A4ModernDocumentTemplate({
    String? accentHex,
    this.layout = const PrintTemplateLayout(),
    this.previewContrast = false,
  }) : accent = accentHex != null && _hex.hasMatch(accentHex)
           ? PdfColor.fromHex(accentHex)
           : _ink;

  final PdfColor accent;

  /// Orientation, text sizes, company block and terms from Print settings.
  final PrintTemplateLayout layout;

  /// For the small on-screen settings preview only: draws the light grey
  /// detail text in dark ink so it stays legible when the page is shrunk.
  /// Printed and shared PDFs always leave this off.
  final bool previewContrast;

  PdfColor get _tint => _mix(0.08);
  PdfColor get _tintStrong => _mix(0.16);

  /// [accent] at [alpha] over white.
  PdfColor _mix(double alpha) => PdfColor(
    1 - (1 - accent.red) * alpha,
    1 - (1 - accent.green) * alpha,
    1 - (1 - accent.blue) * alpha,
  );

  @override
  String get id => 'a4_modern_document_v1';

  @override
  bool supports(PrintableDocumentKind kind) => kind.isCommercial;

  /// A landscape bill that fits on one page sits in the middle of it
  /// instead of hugging the top.
  static bool centresOnPage(PrintTemplateLayout layout, int pageCount) =>
      layout.landscape && pageCount == 1;

  @override
  Future<Uint8List> render(PrintableDocument document) async {
    await InvoicePdfFonts.ensureLoaded();
    return runZoned(
      () => layout.apply(() => _render(document)),
      zoneValues: {_previewContrastKey: previewContrast},
    );
  }

  Future<Uint8List> _render(PrintableDocument document) async {
    final config = CommercialDocumentLayoutConfig.forDocument(document);
    final showTax = _num(document.totals.taxAmount) > 0;
    final pdf = pw.Document();
    const margin = 32.0;

    final pageTheme = pw.PageTheme(
      pageFormat: layout.pageFormat,
      margin: const pw.EdgeInsets.fromLTRB(margin, 36, margin, 28),
      buildBackground: (context) => pw.FullPage(
        ignoreMargins: true,
        child: pw.Stack(
          children: [
            pw.Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: pw.Container(height: 6, color: accent),
            ),
            ?InvoicePdfWidgets.watermark(document.metadata.status),
          ],
        ),
      ),
    );
    pw.Widget footer(pw.Context context) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _line, width: 0.6)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Powered by Billing Baba',
            style: _t(7.5, color: PdfColors.grey500),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: _t(7.5, color: PdfColors.grey500),
          ),
        ],
      ),
    );
    final signature = pw.Align(
      alignment: pw.Alignment.centerRight,
      child: InvoicePdfWidgets.signatureBlock(
        signatureBytes: document.assets.signatureBytes,
      ),
    );
    List<pw.Widget> content() => [
      _header(document, config),
      pw.SizedBox(height: 18),
      _infoRow(document, config),
      pw.SizedBox(height: 16),
      _table(document, showTax: showTax),
      pw.SizedBox(height: 14),
      if (layout.landscape)
        // Landscape pages are short: notes and terms sit beside the totals,
        // the signature under them, so the bill stays compact.
        _totals(
          document,
          config,
          showTax: showTax,
          besideTotals: _lower(document, config),
          underTotals: [pw.SizedBox(height: 10), signature],
        )
      else ...[
        _totals(document, config, showTax: showTax),
        ..._lower(document, config),
        pw.SizedBox(height: 26),
        signature,
      ],
    ];

    pdf.addPage(
      pw.MultiPage(
        pageTheme: pageTheme,
        footer: footer,
        build: (_) => content(),
      ),
    );
    final bytes = await pdf.save();
    if (!centresOnPage(layout, pdf.document.pdfPageList.pages.length)) {
      return bytes;
    }
    // It fits on one landscape page: lay it out again, centred between the
    // accent bar and the footer.
    final centred = pw.Document()
      ..addPage(
        pw.Page(
          pageTheme: pageTheme,
          build: (context) => pw.Column(
            children: [
              pw.Expanded(
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: content(),
                ),
              ),
              footer(context),
            ],
          ),
        ),
      );
    return centred.save();
  }

  pw.Widget _header(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
  ) {
    final company = document.company.profile;
    final meta = document.metadata;
    final logo = layout.showLogo ? document.assets.logoBytes : null;
    final date = DateTime.tryParse(meta.documentDate);
    final contact = [
      if (layout.showPhone && _has(company.phone))
        'Phone: ${company.phone!.trim()}',
      if (_has(company.email)) 'Email: ${company.email!.trim()}',
      if (layout.showGstin && _has(company.gstin))
        'GSTIN: ${company.gstin!.trim()}',
    ];
    final payment = _paymentBadge(document);

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          // Company text uses the "Company Text Size" from Print settings.
          child: InvoicePdfFonts.asCompany(
            () => pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (logo != null) ...[
                  InvoicePdfWidgets.companyLogo(bytes: logo, size: 46),
                  pw.SizedBox(width: 10),
                ],
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      if (layout.showCompanyName)
                        pw.Text(company.name, style: _t(15, bold: true)),
                      if (layout.showAddress && _has(company.address))
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 3),
                          child: pw.Text(
                            company.address!.trim(),
                            style: _t(9, color: _muted),
                          ),
                        ),
                      for (final c in contact)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 1),
                          child: pw.Text(c, style: _t(8.5, color: _muted)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        pw.SizedBox(width: 16),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              config.title,
              style: _t(
                17,
                bold: true,
                color: accent,
              ).copyWith(letterSpacing: 1.2),
            ),
            pw.SizedBox(height: 4),
            pw.Text('#${meta.displayNumber}', style: _t(10.5, bold: true)),
            pw.SizedBox(height: 1),
            pw.Text(
              'Date: ${date != null ? _date.format(date) : meta.documentDate}',
              style: _t(9, color: _muted),
            ),
            if (payment != null) ...[pw.SizedBox(height: 6), payment],
          ],
        ),
      ],
    );
  }

  /// Paid / Partly paid / Unpaid, for invoices that carry payment totals.
  pw.Widget? _paymentBadge(PrintableDocument document) {
    final due = document.totals.balanceDue;
    if (document.kind != PrintableDocumentKind.saleInvoice || due == null) {
      return null;
    }
    final paid = _num(document.totals.paidAmount ?? '0');
    final (label, bg, fg, border) = _num(due) <= 0
        ? ('Paid', 0xFFECFDF5, 0xFF065F46, 0xFFA7F3D0)
        : paid > 0
        ? ('Partly paid', 0xFFFFFBEB, 0xFF92400E, 0xFFFDE68A)
        : ('Unpaid', 0xFFFFF1F2, 0xFF9F1239, 0xFFFECDD3);
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromInt(bg),
        border: pw.Border.all(color: PdfColor.fromInt(border), width: 0.6),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
      ),
      child: pw.Text(
        label,
        style: _t(8, bold: true, color: PdfColor.fromInt(fg)),
      ),
    );
  }

  pw.Widget _infoRow(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
  ) {
    final party = document.party?.dto;
    final due = document.totals.balanceDue;
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: _card(
            children: [
              _label(config.partyHeading),
              if (party == null)
                pw.Text(config.emptyPartyLabel, style: _t(9, color: _muted))
              else ...[
                pw.Text(party.name, style: _t(10.5, bold: true)),
                if (_has(party.mobile))
                  pw.Text(party.mobile!, style: _t(9, color: _body)),
                if (_has(party.email))
                  pw.Text(party.email!, style: _t(9, color: _body)),
                if (_has(party.gstin))
                  pw.Text('GSTIN: ${party.gstin}', style: _t(9, color: _body)),
                if (_has(party.state))
                  pw.Text('State: ${party.state}', style: _t(9, color: _body)),
              ],
            ],
          ),
        ),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: _card(
            fill: _tint,
            borderColor: _tintStrong,
            end: true,
            children: due != null
                ? [
                    _label('Amount due'),
                    pw.Text(
                      _fmt(due),
                      style: _t(16, bold: true, color: accent),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Total ${_fmt(document.totals.totalAmount)} · '
                      'Paid ${_fmt(document.totals.paidAmount ?? '0')}',
                      style: _t(8.5, color: _muted),
                    ),
                  ]
                : [
                    _label('Total'),
                    pw.Text(
                      _fmt(document.totals.totalAmount),
                      style: _t(16, bold: true, color: accent),
                    ),
                  ],
          ),
        ),
      ],
    );
  }

  pw.Widget _table(PrintableDocument document, {required bool showTax}) {
    pw.Widget head(String text, {bool right = false}) => pw.Container(
      color: _tint,
      padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      alignment: right ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
      child: pw.Text(
        text.toUpperCase(),
        style: _t(7.5, bold: true, color: accent).copyWith(letterSpacing: 0.6),
      ),
    );
    pw.Widget cell(pw.Widget child, {bool right = false}) => pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      alignment: right ? pw.Alignment.topRight : pw.Alignment.topLeft,
      child: child,
    );
    pw.Widget num(String text) =>
        cell(pw.Text(text, style: _t(9)), right: true);

    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: pw.BoxDecoration(
          border: pw.Border.symmetric(
            horizontal: pw.BorderSide(color: _tintStrong, width: 0.8),
          ),
        ),
        repeat: true,
        children: [
          head('#'),
          head('Item'),
          head('Qty', right: true),
          head('Rate', right: true),
          if (showTax) head('Tax', right: true),
          head('Amount', right: true),
        ],
      ),
      for (final (i, item) in document.lines.indexed)
        pw.TableRow(
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.6)),
          ),
          children: [
            cell(pw.Text('${i + 1}', style: _t(9, color: _muted))),
            cell(_itemCell(item)),
            num('${_qty(item.line.quantity)} ${item.line.unit}'),
            num(_fmt(item.line.unitPrice)),
            if (showTax) num(_fmt(_lineTax(item).toString())),
            cell(
              pw.Text(_fmt(item.line.lineTotal), style: _t(9, bold: true)),
              right: true,
            ),
          ],
        ),
    ];
    return pw.Table(
      columnWidths: {
        0: const pw.FixedColumnWidth(22),
        1: const pw.FlexColumnWidth(),
        2: const pw.IntrinsicColumnWidth(),
        3: const pw.IntrinsicColumnWidth(),
        if (showTax) 4: const pw.IntrinsicColumnWidth(),
        (showTax ? 5 : 4): const pw.IntrinsicColumnWidth(),
      },
      children: rows,
    );
  }

  pw.Widget _itemCell(PrintableLineItem item) {
    final discount = _num(item.line.discountAmount);
    final details = item.details;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(item.displayName, style: _t(9, bold: true)),
        if (details != null)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 1),
            child: pw.Text(details, style: _t(7.5, color: _muted)),
          ),
        if (discount > 0)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 1),
            child: pw.Text(
              'Discount ${_fmt(item.line.discountAmount)}',
              style: _t(7.5, color: _muted),
            ),
          ),
      ],
    );
  }

  pw.Widget _totals(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config, {
    required bool showTax,
    List<pw.Widget> besideTotals = const [],
    List<pw.Widget> underTotals = const [],
  }) {
    final t = document.totals;
    final words = config.showAmountInWords
        ? PrintAmountWords.fromAmount(t.totalAmount)
        : '';
    pw.Widget row(String label, String value, {bool strong = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                label,
                style: _t(9, bold: strong, color: _body),
              ),
              pw.Text(
                value,
                style: _t(9, bold: strong, color: _body),
              ),
            ],
          ),
        );
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (words.isNotEmpty) ...[
                _label('Amount in words'),
                pw.Text(words, style: _t(9, bold: true)),
              ],
              ...besideTotals,
            ],
          ),
        ),
        pw.SizedBox(width: 20),
        pw.SizedBox(
          width: 200,
          child: pw.Column(
            children: [
              row('Subtotal', _fmt(t.subtotal)),
              if (_num(t.discountTotal) > 0)
                row('Discount', '−${_fmt(t.discountTotal)}'),
              if (showTax) row('Tax', _fmt(t.taxAmount)),
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 4),
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 7,
                ),
                decoration: pw.BoxDecoration(
                  color: accent,
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(5),
                  ),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'Total',
                      style: _t(10.5, bold: true, color: PdfColors.white),
                    ),
                    pw.Text(
                      _fmt(t.totalAmount),
                      style: _t(10.5, bold: true, color: PdfColors.white),
                    ),
                  ],
                ),
              ),
              if (t.paidAmount != null) row('Paid', _fmt(t.paidAmount!)),
              if (t.balanceDue != null)
                pw.Container(
                  margin: const pw.EdgeInsets.only(top: 2),
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(
                      top: pw.BorderSide(color: _line, width: 0.6),
                    ),
                  ),
                  child: row('Balance due', _fmt(t.balanceDue!), strong: true),
                ),
              ...underTotals,
            ],
          ),
        ),
      ],
    );
  }

  List<pw.Widget> _lower(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
  ) {
    final blocks = <(String, String)>[
      if (_has(document.metadata.notes))
        ('Notes', document.metadata.notes!.trim()),
      if (layout.terms case final terms?) ('Terms & conditions', terms),
    ];
    return [
      for (final (label, text) in blocks) ...[
        pw.SizedBox(height: 14),
        _label(label),
        pw.Text(text, style: _t(8.5, color: _body)),
      ],
      if (config.footerNote != null) ...[
        pw.SizedBox(height: 14),
        pw.Text(config.footerNote!, style: _t(8, color: _muted)),
      ],
    ];
  }

  pw.Widget _card({
    required List<pw.Widget> children,
    PdfColor? fill,
    PdfColor borderColor = _line,
    bool end = false,
  }) => pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 11, vertical: 9),
    decoration: pw.BoxDecoration(
      color: fill,
      border: pw.Border.all(color: borderColor, width: 0.8),
      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
    ),
    child: pw.Column(
      crossAxisAlignment: end
          ? pw.CrossAxisAlignment.end
          : pw.CrossAxisAlignment.start,
      children: children,
    ),
  );

  pw.Widget _label(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 3),
    child: pw.Text(
      text.toUpperCase(),
      style: _t(7.5, bold: true, color: _muted).copyWith(letterSpacing: 0.8),
    ),
  );

  static pw.TextStyle _t(double size, {bool bold = false, PdfColor? color}) =>
      pw.TextStyle(
        font: bold
            ? (InvoicePdfFonts.bold ?? InvoicePdfFonts.regular)
            : InvoicePdfFonts.regular,
        fontSize: InvoicePdfFonts.scaled(size),
        color: _legible(color ?? _ink),
        fontFallback: [?InvoicePdfFonts.symbols],
      );

  /// In preview contrast mode, grey text becomes ink; other colours
  /// (white on the accent, status pills) are kept.
  static PdfColor _legible(PdfColor color) {
    if (Zone.current[_previewContrastKey] != true) return color;
    if (color == _muted || color == _body || color == PdfColors.grey500) {
      return _ink;
    }
    return color;
  }

  static bool _has(String? v) => v != null && v.trim().isNotEmpty;

  static double _num(String v) => double.tryParse(v) ?? 0;

  static double _lineTax(PrintableLineItem item) =>
      _num(item.line.cgstAmount) +
      _num(item.line.sgstAmount) +
      _num(item.line.igstAmount);

  static String _fmt(String v) {
    final n = double.tryParse(v);
    return n == null ? v : _money.format(n);
  }

  static String _qty(String v) {
    final n = double.tryParse(v);
    if (n == null) return v;
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }
}
