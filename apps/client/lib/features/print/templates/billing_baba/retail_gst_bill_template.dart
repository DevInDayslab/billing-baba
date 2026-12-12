import 'package:billing_baba/features/print/application/print_amount_words.dart';
import 'package:billing_baba/features/print/models/printable_document.dart';
import 'package:billing_baba/features/print/models/printable_document_kind.dart';
import 'package:billing_baba/features/print/templates/billing_baba/bill_math.dart';
import 'package:billing_baba/features/print/templates/billing_baba/billing_baba_template.dart';
import 'package:billing_baba/features/print/templates/commercial_document_layout_config.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

typedef _B = BillingBabaTemplate;

/// Shop-counter GST bill: logo header, invoice band, items with tax, UPI QR
/// and received/balance.
class RetailGstBillTemplate extends BillingBabaTemplate {
  RetailGstBillTemplate({this.showUpiQr = true, super.layout});

  /// The "Bank details / UPI" print setting.
  final bool showUpiQr;

  @override
  String get id => 'bb_retail_gst_bill_v1';

  /// Received and balance of a sale invoice; (null, null) for anything else.
  static (double?, double?) payment(PrintableDocument document) {
    if (document.kind != PrintableDocumentKind.saleInvoice) return (null, null);
    final totals = document.totals;
    final paid = double.tryParse(
      totals.paidAmount ?? document.salesDocument?.paidAmount ?? '',
    );
    var due = double.tryParse(totals.balanceDue ?? '');
    final total = double.tryParse(totals.totalAmount) ?? 0;
    if (due == null && paid != null) due = paid >= total ? 0 : total - paid;
    return (paid, due);
  }

  /// The UPI payment link for the amount still due, or null when there is
  /// nothing to collect or no UPI id (same link as the server PDFs).
  static String? upiLink(PrintableDocument document) {
    if (document.kind != PrintableDocumentKind.saleInvoice) return null;
    final upiId = document.company.profile.upiId?.trim() ?? '';
    final due =
        payment(document).$2 ??
        double.tryParse(document.totals.totalAmount) ??
        0;
    if (upiId.isEmpty || due <= 0) return null;
    return Uri(
      scheme: 'upi',
      host: 'pay',
      queryParameters: {
        'pa': upiId,
        'pn': document.company.profile.name,
        'am': due.toStringAsFixed(2),
        'tn': 'Invoice_${document.metadata.displayNumber}',
        'cu': 'INR',
      },
    ).toString();
  }

  @override
  List<pw.Widget> content(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
  ) {
    final lines = BillMath.lines(document.lines);
    final logo = layout.showLogo ? _B.image(document.assets.logoBytes) : null;
    return [
      pw.Row(
        children: [
          pw.Text(titleFor(document, config), style: _B.t(10, bold: true)),
          if (document.kind == PrintableDocumentKind.saleInvoice)
            pw.Container(
              margin: const pw.EdgeInsets.only(left: 8),
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 5,
                vertical: 1,
              ),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _B.muted, width: 0.6),
              ),
              child: pw.Text(
                'ORIGINAL FOR RECIPIENT',
                style: _B.t(8, color: _B.muted),
              ),
            ),
        ],
      ),
      pw.SizedBox(height: 14),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (logo != null)
            pw.Container(
              width: 80,
              height: 70,
              margin: const pw.EdgeInsets.only(right: 16),
              child: pw.Image(logo, fit: pw.BoxFit.contain),
            ),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: companyLines(document, nameSize: 19, showPan: true),
            ),
          ),
        ],
      ),
      pw.SizedBox(height: 10),
      pw.Container(height: 5, color: _B.rule),
      _band(document, config),
      pw.SizedBox(height: 8),
      pw.Text(config.partyHeading.toUpperCase(), style: _B.t(9, bold: true)),
      ...partyLines(document, config),
      pw.SizedBox(height: 10),
      _table(lines, priced: config.showLinePricing),
      pw.SizedBox(height: 10),
      _closing(document, config, lines),
      pw.SizedBox(height: 14),
      signatory(document),
    ];
  }

  pw.Widget _band(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
  ) {
    final meta = document.metadata;
    pw.Widget pair(String label, String value) => pw.RichText(
      text: pw.TextSpan(
        children: [
          pw.TextSpan(text: '$label:  ', style: _B.t(9.5, bold: true)),
          pw.TextSpan(text: value, style: _B.t(9.5)),
        ],
      ),
    );
    return pw.Container(
      color: _B.band,
      padding: const pw.EdgeInsets.all(9),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pair(config.documentNumberLabel, meta.displayNumber),
          if (config.showSupplierInvoiceNumber &&
              _B.has(meta.supplierInvoiceNumber))
            pair('Supplier Inv.', meta.supplierInvoiceNumber!),
          pair('Date', _B.date(meta.documentDate)),
        ],
      ),
    );
  }

  pw.Widget _table(List<BillLine> lines, {required bool priced}) {
    final widths = <pw.TableColumnWidth>[
      const pw.FlexColumnWidth(),
      const pw.FixedColumnWidth(60),
      const pw.FixedColumnWidth(56),
      if (priced) ...[
        const pw.FixedColumnWidth(70),
        const pw.FixedColumnWidth(66),
        const pw.FixedColumnWidth(76),
      ],
    ];
    const side = pw.BorderSide(color: _B.rule);
    const hair = pw.BorderSide(color: PdfColors.grey300, width: 0.6);
    final showTax = lines.any((l) => l.tax > 0);
    final quantity = lines.fold<double>(0, (s, l) => s + l.quantity);
    final tax = lines.fold<double>(0, (s, l) => s + l.tax);
    final total = lines.fold<double>(0, (s, l) => s + l.total);

    return pw.Table(
      columnWidths: widths.asMap(),
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: side, bottom: side),
          ),
          children: [
            _B.text('ITEMS', bold: true),
            _B.text('HSN', bold: true),
            _B.right('QTY.', bold: true),
            if (priced) ...[
              _B.right('RATE', bold: true),
              _B.right(showTax ? 'TAX' : '', bold: true),
              _B.right('AMOUNT', bold: true),
            ],
          ],
        ),
        for (final line in lines)
          pw.TableRow(
            decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: hair),
            ),
            children: [
              _B.cell(_B.itemText(line.item)),
              _B.text(line.item.hsnCode ?? ''),
              _B.right('${_B.qty(line.quantity)} ${line.item.line.unit}'),
              if (priced) ...[
                _B.right(_B.money(line.preTaxRate)),
                line.tax > 0
                    ? _B.right(
                        '${_B.money(line.tax)}\n(${BillMath.percent(line.taxRate)}%)',
                      )
                    : pw.SizedBox(),
                _B.right(_B.money(line.total)),
              ],
            ],
          ),
        pw.TableRow(
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: side, bottom: side),
          ),
          children: [
            _B.text('SUBTOTAL', bold: true),
            pw.SizedBox(),
            _B.right(_B.qty(quantity), bold: true),
            if (priced) ...[
              pw.SizedBox(),
              _B.right(showTax ? _B.rupees(tax) : '', bold: true),
              _B.right(_B.rupees(total), bold: true),
            ],
          ],
        ),
      ],
    );
  }

  pw.Widget _closing(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
    List<BillLine> lines,
  ) {
    final upi = showUpiQr ? upiLink(document) : null;
    final totals = document.totals;
    final total = double.tryParse(totals.totalAmount) ?? 0;
    final (paid, due) = payment(document);
    final rows = BillMath.taxRows(lines, byHsn: false);
    final taxable = lines.fold<double>(0, (s, l) => s + l.taxable);
    final adjustment =
        total - taxable - lines.fold<double>(0, (s, l) => s + l.tax);
    final notes = document.metadata.notes;

    pw.Widget row(String label, double value, {bool strong = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(label, style: _B.t(strong ? 10 : 9, bold: strong)),
              pw.Text(
                _B.rupees(value),
                style: _B.t(strong ? 10 : 9, bold: strong),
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
              if (upi != null) ...[
                pw.Text('PAYMENT QR CODE', style: _B.t(9, bold: true)),
                pw.SizedBox(height: 4),
                pw.Row(
                  children: [
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: upi,
                      drawText: false,
                      width: 72,
                      height: 72,
                    ),
                    pw.SizedBox(width: 8),
                    pw.Text(
                      'UPI ID:\n${document.company.profile.upiId!.trim()}',
                      style: _B.t(8.5),
                    ),
                  ],
                ),
                pw.SizedBox(height: 8),
              ],
              if (_B.has(notes)) pw.Text(notes!.trim(), style: _B.t(8.5)),
              if (layout.terms case final terms?) ...[
                pw.Text('TERMS AND CONDITIONS', style: _B.t(9, bold: true)),
                pw.Text(terms, style: _B.t(8.5)),
              ],
              if (config.footerNote case final note?)
                pw.Text(note, style: _B.t(8, color: _B.muted)),
            ],
          ),
        ),
        pw.SizedBox(width: 24),
        pw.SizedBox(
          width: 210,
          child: !config.showLinePricing
              ? pw.SizedBox()
              : pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    if (rows.isNotEmpty) row('TAXABLE AMOUNT', taxable),
                    for (final r in rows) ...[
                      if (r.cgst > 0)
                        row('CGST @${BillMath.percent(r.rate / 2)}%', r.cgst),
                      if (r.sgst > 0)
                        row('SGST @${BillMath.percent(r.rate / 2)}%', r.sgst),
                      if (r.igst > 0)
                        row('IGST @${BillMath.percent(r.rate)}%', r.igst),
                    ],
                    if (adjustment.abs() >= 0.005) row('Round Off', adjustment),
                    pw.Divider(color: _B.rule, thickness: 0.6),
                    row('TOTAL AMOUNT', total, strong: true),
                    pw.Divider(color: PdfColors.grey400, thickness: 0.6),
                    if (paid != null) row('Received Amount', paid),
                    if (due != null) row('Balance', due, strong: true),
                    if (config.showAmountInWords) ...[
                      pw.SizedBox(height: 6),
                      pw.Text(
                        'Total Amount (in words)',
                        style: _B.t(9, bold: true),
                        textAlign: pw.TextAlign.right,
                      ),
                      pw.Text(
                        PrintAmountWords.fromAmount(totals.totalAmount),
                        style: _B.t(8.5),
                        textAlign: pw.TextAlign.right,
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
