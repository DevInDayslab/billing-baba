import 'package:billing_baba/features/print/application/print_amount_words.dart';
import 'package:billing_baba/features/print/models/printable_document.dart';
import 'package:billing_baba/features/print/templates/billing_baba/bill_math.dart';
import 'package:billing_baba/features/print/templates/billing_baba/billing_baba_template.dart';
import 'package:billing_baba/features/print/templates/commercial_document_layout_config.dart';
import 'package:pdf/widgets.dart' as pw;

typedef _B = BillingBabaTemplate;

/// Fully boxed tax invoice: party blocks beside the bill details, tax lines
/// inside the item table, HSN/SAC summary and declaration.
class ClassicTaxInvoiceTemplate extends BillingBabaTemplate {
  ClassicTaxInvoiceTemplate({super.layout});

  static const _side = pw.BorderSide(color: _B.rule, width: 0.6);
  static const _boxed = pw.TableBorder(
    left: _side,
    right: _side,
    top: _side,
    bottom: _side,
    verticalInside: _side,
  );

  @override
  String get id => 'bb_classic_tax_invoice_v1';

  @override
  List<pw.Widget> content(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
  ) {
    final lines = BillMath.lines(document.lines);
    final priced = config.showLinePricing;
    final rows = priced ? BillMath.taxRows(lines) : <BillTaxRow>[];
    final words = config.showAmountInWords
        ? PrintAmountWords.fromAmount(document.totals.totalAmount)
        : '';
    return [
      pw.Center(
        child: pw.Text(
          _titleCase(titleFor(document, config)),
          style: _B.t(13, bold: true),
        ),
      ),
      pw.SizedBox(height: 6),
      _head(document, config),
      _items(document, lines, priced: priced),
      if (words.isNotEmpty)
        _box(
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Amount Chargeable (in words)', style: _B.t(8)),
                  pw.Text('E. & O.E', style: _B.t(8)),
                ],
              ),
              pw.Text(words, style: _B.t(9.5, bold: true)),
            ],
          ),
        ),
      if (rows.isNotEmpty) ...[
        _taxSummary(rows),
        _box(
          pw.Text(
            'Tax Amount (in words): ${PrintAmountWords.fromAmount(rows.fold<double>(0, (s, r) => s + r.tax).toStringAsFixed(2))}',
            style: _B.t(8.5, bold: true),
          ),
        ),
      ],
      _closing(document, config),
      pw.SizedBox(height: 4),
      pw.Center(
        child: pw.Text('This is a computer generated document', style: _B.t(8)),
      ),
    ];
  }

  pw.Widget _box(pw.Widget child) => pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.all(5),
    decoration: const pw.BoxDecoration(
      border: pw.Border(left: _side, right: _side, bottom: _side),
    ),
    child: child,
  );

  pw.Widget _head(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
  ) {
    final meta = document.metadata;
    final logo = layout.showLogo ? _B.image(document.assets.logoBytes) : null;
    pw.Widget block(List<pw.Widget> children, {bool last = false}) =>
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(5),
          decoration: pw.BoxDecoration(
            border: last ? null : const pw.Border(bottom: _side),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: children,
          ),
        );

    final details = <(String, String)>[
      (config.documentNumberLabel, meta.displayNumber),
      ('Dated', _B.date(meta.documentDate)),
      if (config.showSupplierInvoiceNumber &&
          _B.has(meta.supplierInvoiceNumber))
        ('Supplier Invoice No', meta.supplierInvoiceNumber!),
      if (config.showDueDate && _B.has(meta.dueDate))
        ('Due Date', _B.date(meta.dueDate!)),
      if (_B.has(meta.paymentMode)) ('Mode of Payment', meta.paymentMode!),
    ];

    return pw.Table(
      border: _boxed,
      columnWidths: const {
        0: pw.FlexColumnWidth(),
        1: pw.FlexColumnWidth(),
      },
      children: [
        pw.TableRow(
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                block([
                  if (logo != null)
                    pw.SizedBox(
                      height: 34,
                      child: pw.Image(logo, fit: pw.BoxFit.contain),
                    ),
                  ...companyLines(document, nameSize: 11),
                ]),
                block([
                  pw.Text(config.partyHeading, style: _B.t(8, color: _B.muted)),
                  ...partyLines(document, config),
                ], last: true),
              ],
            ),
            // Bill details, two to a row.
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < details.length; i += 2)
                  pw.Table(
                    border: const pw.TableBorder(
                      bottom: _side,
                      verticalInside: _side,
                    ),
                    columnWidths: const {
                      0: pw.FlexColumnWidth(),
                      1: pw.FlexColumnWidth(),
                    },
                    children: [
                      pw.TableRow(
                        verticalAlignment: pw.TableCellVerticalAlignment.full,
                        children: [
                          for (var j = i; j < i + 2; j++)
                            j < details.length
                                ? _detail(details[j].$1, details[j].$2)
                                : pw.SizedBox(),
                        ],
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  pw.Widget _detail(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.fromLTRB(5, 3, 5, 5),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: _B.t(7.5, color: _B.muted)),
        pw.Text(value, style: _B.t(9, bold: true)),
      ],
    ),
  );

  pw.Widget _items(
    PrintableDocument document,
    List<BillLine> lines, {
    required bool priced,
  }) {
    final total = double.tryParse(document.totals.totalAmount) ?? 0;
    final tax = lines.fold<double>(0, (s, l) => s + l.tax);
    final taxable = lines.fold<double>(0, (s, l) => s + l.taxable);
    final quantity = lines.fold<double>(0, (s, l) => s + l.quantity);
    // Whatever the document total holds beyond the lines (rounding, charges).
    final adjustment = total - taxable - tax;

    final columns = priced
        ? const <pw.TableColumnWidth>[
            pw.FixedColumnWidth(22),
            pw.FlexColumnWidth(),
            pw.FixedColumnWidth(58),
            pw.FixedColumnWidth(52),
            pw.FixedColumnWidth(56),
            pw.FixedColumnWidth(30),
            pw.FixedColumnWidth(34),
            pw.FixedColumnWidth(70),
          ]
        : const <pw.TableColumnWidth>[
            pw.FixedColumnWidth(22),
            pw.FlexColumnWidth(),
            pw.FixedColumnWidth(70),
            pw.FixedColumnWidth(70),
          ];

    List<pw.Widget> row(
      String sl,
      pw.Widget description, {
      String hsn = '',
      String qty = '',
      String rate = '',
      String per = '',
      String disc = '',
      String amount = '',
    }) => [
      _B.text(sl, align: pw.Alignment.topCenter),
      description,
      _B.text(hsn),
      _B.right(qty, bold: true),
      if (priced) ...[
        _B.right(rate),
        _B.text(per),
        _B.right(disc),
        _B.right(amount, bold: true),
      ],
    ];

    pw.Widget label(String value) => _B.cell(
      pw.Text(value, style: _B.t(9, bold: true)),
      align: pw.Alignment.topRight,
    );

    return pw.Table(
      border: _boxed,
      columnWidths: columns.asMap(),
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: _side)),
          children: [
            for (final h in [
              'Sl',
              'Description of Goods',
              'HSN/SAC',
              'Quantity',
              if (priced) ...['Rate', 'per', 'Disc %', 'Amount'],
            ])
              _B.text(h, align: pw.Alignment.topCenter, size: 8),
          ],
        ),
        for (final (i, line) in lines.indexed)
          pw.TableRow(
            children: row(
              '${i + 1}',
              _B.cell(_B.itemText(line.item)),
              hsn: line.item.hsnCode ?? '',
              qty: '${_B.qty(line.quantity)} ${line.item.line.unit}',
              rate: _B.money(line.preTaxRate),
              per: line.item.line.unit,
              disc: line.discountPercent > 0
                  ? BillMath.percent(line.discountPercent)
                  : '',
              amount: _B.money(line.taxable),
            ),
          ),
        if (priced)
          for (final (name, value) in [
            ('CGST', lines.fold<double>(0, (s, l) => s + l.cgst)),
            ('SGST', lines.fold<double>(0, (s, l) => s + l.sgst)),
            ('IGST', lines.fold<double>(0, (s, l) => s + l.igst)),
            ('Round Off', adjustment),
          ])
            if (value.abs() >= 0.005)
              pw.TableRow(
                children: row('', label(name), amount: _B.money(value)),
              ),
        pw.TableRow(
          decoration: const pw.BoxDecoration(border: pw.Border(top: _side)),
          children: row(
            '',
            label('Total'),
            qty: _B.qty(quantity),
            amount: _B.rupees(total),
          ),
        ),
      ],
    );
  }

  pw.Widget _taxSummary(List<BillTaxRow> rows) {
    final igstOnly = rows.every((r) => r.cgst == 0 && r.sgst == 0);
    final total = BillTaxRow('Total', 0);
    for (final r in rows) {
      total
        ..taxable += r.taxable
        ..cgst += r.cgst
        ..sgst += r.sgst
        ..igst += r.igst;
    }
    List<pw.Widget> cells(BillTaxRow r, {bool bold = false}) => [
      _B.right(r.hsn, bold: bold),
      _B.right(_B.money(r.taxable), bold: bold),
      if (igstOnly) ...[
        _B.right(bold ? '' : '${BillMath.percent(r.rate)}%'),
        _B.right(_B.money(r.igst), bold: bold),
      ] else ...[
        _B.right(bold ? '' : '${BillMath.percent(r.rate / 2)}%'),
        _B.right(_B.money(r.cgst), bold: bold),
        _B.right(bold ? '' : '${BillMath.percent(r.rate / 2)}%'),
        _B.right(_B.money(r.sgst), bold: bold),
      ],
      _B.right(_B.money(r.tax), bold: bold),
    ];

    return pw.Table(
      border: _boxed,
      columnWidths: {0: const pw.FlexColumnWidth(2)},
      defaultColumnWidth: const pw.FlexColumnWidth(),
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: _side)),
          children: [
            for (final h in [
              'HSN/SAC',
              'Taxable Value',
              if (igstOnly) ...[
                'IGST Rate',
                'IGST Amount',
              ] else ...[
                'CGST Rate',
                'CGST Amount',
                'SGST Rate',
                'SGST Amount',
              ],
              'Total Tax',
            ])
              _B.text(h, align: pw.Alignment.topCenter, size: 7.5),
          ],
        ),
        for (final r in rows) pw.TableRow(children: cells(r)),
        pw.TableRow(
          decoration: const pw.BoxDecoration(border: pw.Border(top: _side)),
          children: cells(total, bold: true),
        ),
      ],
    );
  }

  pw.Widget _closing(
    PrintableDocument document,
    CommercialDocumentLayoutConfig config,
  ) {
    final pan = BillMath.panFromGstin(document.company.profile.gstin);
    final notes = document.metadata.notes;
    return _box(
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (layout.showGstin && pan != null)
                  pw.Text("Company's PAN: $pan", style: _B.t(8.5, bold: true)),
                if (_B.has(notes))
                  pw.Text('Remarks: ${notes!.trim()}', style: _B.t(8)),
                if (layout.terms case final terms?) ...[
                  pw.SizedBox(height: 4),
                  pw.Text('Terms and Conditions', style: _B.t(8, bold: true)),
                  pw.Text(terms, style: _B.t(8)),
                ],
                if (config.footerNote case final note?)
                  pw.Text(note, style: _B.t(8, color: _B.muted)),
              ],
            ),
          ),
          pw.SizedBox(width: 12),
          signatory(document),
        ],
      ),
    );
  }

  static String _titleCase(String v) => v
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0] + w.substring(1).toLowerCase())
      .join(' ');
}
