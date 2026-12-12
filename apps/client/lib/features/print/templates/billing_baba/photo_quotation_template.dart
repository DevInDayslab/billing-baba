import 'dart:typed_data';

import 'package:billing_baba/features/print/models/printable_document.dart';
import 'package:billing_baba/features/print/models/printable_document_kind.dart';
import 'package:billing_baba/features/print/templates/billing_baba/bill_math.dart';
import 'package:billing_baba/features/print/templates/billing_baba/billing_baba_template.dart';
import 'package:billing_baba/features/print/templates/commercial_document_layout_config.dart';
import 'package:pdf/widgets.dart' as pw;

typedef _B = BillingBabaTemplate;

/// Catalogue-style quotation: a photo, code and MRP beside every item.
class PhotoQuotationTemplate extends BillingBabaTemplate {
  PhotoQuotationTemplate({this.itemImages = const {}, super.layout});

  /// Item id → photo bytes; items without one print "No image".
  final Map<String, Uint8List> itemImages;

  @override
  String get id => 'bb_photo_quotation_v1';

  @override
  List<pw.Widget> content(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
  ) {
    final lines = BillMath.lines(document.lines);
    final logo = layout.showLogo ? _B.image(document.assets.logoBytes) : null;
    final notes = document.metadata.notes;
    return [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (logo != null)
            pw.SizedBox(
              width: 140,
              height: 70,
              child: pw.Image(
                logo,
                fit: pw.BoxFit.contain,
                alignment: pw.Alignment.topLeft,
              ),
            ),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  _B.date(document.metadata.documentDate),
                  style: _B.t(9),
                ),
                pw.SizedBox(height: 6),
                ...companyLines(document, nameSize: 13),
              ],
            ),
          ),
        ],
      ),
      pw.SizedBox(height: 8),
      pw.Divider(color: _B.rule, thickness: 0.6),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('To.', style: _B.t(10, bold: true)),
                pw.SizedBox(height: 4),
                ...partyLines(document, config),
              ],
            ),
          ),
          pw.Text(
            '${config.documentNumberLabel}: ${document.metadata.displayNumber}',
            style: _B.t(9, bold: true),
          ),
        ],
      ),
      pw.Divider(color: _B.rule, thickness: 1.4),
      pw.SizedBox(height: 4),
      pw.Center(
        child: pw.Text(
          document.kind == PrintableDocumentKind.estimate
              ? 'Quotation Items'
              : _titleCase(titleFor(document, config)),
          style: _B.t(16, bold: true),
        ),
      ),
      pw.SizedBox(height: 10),
      _table(lines, priced: config.showLinePricing),
      if (config.showLinePricing)
        pw.Container(
          width: double.infinity,
          alignment: pw.Alignment.centerRight,
          padding: const pw.EdgeInsets.all(7),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _B.rule, width: 0.6),
          ),
          child: pw.Text(
            'Final Price : ${_B.rupees(double.tryParse(document.totals.totalAmount) ?? 0)}',
            style: _B.t(12, bold: true),
          ),
        ),
      pw.SizedBox(height: 10),
      if (_B.has(notes)) pw.Text(notes!.trim(), style: _B.t(8.5)),
      if (config.footerNote case final note?)
        pw.Text('* $note', style: _B.t(8)),
      if (layout.terms case final terms?) ...[
        pw.SizedBox(height: 10),
        pw.Text('TERMS & CONDITION :', style: _B.t(11, bold: true)),
        pw.Text(terms, style: _B.t(8.5)),
      ],
      pw.SizedBox(height: 16),
      pw.Center(child: pw.Text('Thank You.', style: _B.t(12, bold: true))),
      pw.SizedBox(height: 10),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: signatory(document),
      ),
    ];
  }

  pw.Widget _table(List<BillLine> lines, {required bool priced}) {
    // A separate tax column only when tax was added on top of the prices.
    final showTax = priced && lines.any((l) => l.taxOnTop);
    final widths = <pw.TableColumnWidth>[
      const pw.FixedColumnWidth(24),
      const pw.FixedColumnWidth(52),
      const pw.FlexColumnWidth(),
      const pw.FixedColumnWidth(58),
      if (priced) const pw.FixedColumnWidth(48),
      const pw.FixedColumnWidth(30),
      if (priced) ...[
        const pw.FixedColumnWidth(54),
        const pw.FixedColumnWidth(32),
        if (showTax) const pw.FixedColumnWidth(46),
        const pw.FixedColumnWidth(58),
      ],
    ];
    pw.Widget middle(String value, {bool bold = false}) => _B.text(
      value,
      align: pw.Alignment.center,
      bold: bold,
    );

    return pw.Table(
      border: pw.TableBorder.all(color: _B.rule, width: 0.6),
      columnWidths: widths.asMap(),
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: _B.band),
          children: [
            for (final h in [
              'SN',
              'Image',
              'Name',
              'Code',
              if (priced) 'MRP',
              'Qty',
              if (priced) ...[
                'Price',
                'Disc %',
                if (showTax) 'Tax',
                'Final Price',
              ],
            ])
              middle(h, bold: true),
          ],
        ),
        for (final (i, line) in lines.indexed)
          pw.TableRow(
            children: [
              middle('${i + 1}', bold: true),
              _photo(line.item.itemId),
              _B.cell(_B.itemText(line.item), align: pw.Alignment.centerLeft),
              middle(line.code ?? '—'),
              if (priced) middle(line.mrp == null ? '—' : _B.money(line.mrp!)),
              middle(_B.qty(line.quantity)),
              if (priced) ...[
                middle(_B.money(line.gross)),
                middle(BillMath.percent(line.discountPercent)),
                if (showTax) middle(_B.money(line.tax)),
                middle(_B.money(line.total)),
              ],
            ],
          ),
      ],
    );
  }

  pw.Widget _photo(String itemId) {
    final photo = _B.image(itemImages[itemId]);
    return pw.Container(
      height: 48,
      padding: const pw.EdgeInsets.all(3),
      alignment: pw.Alignment.center,
      child: photo == null
          ? pw.Text('No image', style: _B.t(7, color: _B.muted))
          : pw.Image(photo, fit: pw.BoxFit.contain),
    );
  }

  static String _titleCase(String v) => v
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0] + w.substring(1).toLowerCase())
      .join(' ');
}
