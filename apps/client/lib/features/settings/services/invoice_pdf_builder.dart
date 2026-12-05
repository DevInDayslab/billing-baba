import 'dart:typed_data';

import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/features/print/application/print_amount_words.dart';
import 'package:billing_baba/features/print/models/pdf_page_profile.dart';
import 'package:billing_baba/features/print/templates/invoice/invoice_pdf_fonts.dart';
import 'package:billing_baba/features/print/templates/invoice/invoice_pdf_theme.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/invoice_preview_widget.dart'
    show InvoicePreviewWidget;
import 'package:billing_baba/features/settings/utils/thermal_pdf_page_format.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Invoice line used by [InvoicePdfBuilder].
class InvoiceData {
  const InvoiceData({
    required this.invoiceNo,
    required this.date,
    required this.customerName,
    required this.items,
    required this.subtotal,
    required this.tax,
    required this.total,
    this.logoBytes,
    this.title = 'TAX INVOICE',
    this.partyHeading = 'Bill To',
  });

  /// Document title shown top right (TAX INVOICE, QUOTATION, DELIVERY CHALLAN, ...).
  final String title;
  final String invoiceNo;
  final DateTime date;
  final String? customerName;
  final List<InvoiceLineData> items;
  final double subtotal;
  final double tax;
  final double total;
  final Uint8List? logoBytes;

  /// Heading of the party card (Bill To, Supplier, Ship To).
  final String partyHeading;
}

class InvoiceLineData {
  const InvoiceLineData({
    required this.name,
    required this.qty,
    required this.rate,
    required this.amount,
    this.details,
  });

  final String name;
  final num qty;
  final double rate;
  final double amount;

  /// Serial, batch, expiry… of this line ("Batch: B7 · Exp: 2027-03").
  final String? details;

  /// Item name, with the details on a second line when set.
  String get printName =>
      details == null || details!.isEmpty ? name : '$name\n$details';
}

/// Builds printable invoice PDFs from settings + business + invoice data.
///
/// Layout mirrors [InvoicePreviewWidget] so the live preview matches output.
class InvoicePdfBuilder {
  InvoicePdfBuilder({
    required this.settings,
    required this.business,
    required this.invoice,
  });

  final PrintSettings settings;
  final BusinessProfileModel business;
  final InvoiceData invoice;

  static final _currency = NumberFormat.currency(
    locale: 'en_IN',
    symbol: 'Rs ',
    decimalDigits: 2,
  );

  static final _rupee = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static final _thermalDateFormat = DateFormat('dd MMM yyyy, hh:mm a');
  static final _regularDateFormat = DateFormat('dd MMM yyyy');

  Future<pw.Document> build() async {
    await InvoicePdfFonts.ensureLoaded();

    final doc = pw.Document();
    if (settings.printerType == PrinterType.thermal) {
      _buildThermal(doc);
    } else {
      _buildRegular(doc);
    }
    return doc;
  }

  void _buildThermal(pw.Document doc) {
    final pageFormat = _thermalPageFormat();
    final baseSize = _thermalBaseFontSize();

    pw.TextStyle thermalStyle({
      double scale = 1,
      bool emphasized = false,
    }) {
      final bold = settings.useTextStylingBold && emphasized;
      return InvoicePdfFonts.style(
        fontSize: baseSize * scale,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      ).copyWith(lineSpacing: 1.45);
    }

    const gapXs = 3.0;
    const gapSm = 6.0;
    const gapMd = 10.0;
    const gapLg = 14.0;

    doc.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        margin: pw.EdgeInsets.only(
          left: pageFormat.marginLeft,
          top: pageFormat.marginTop,
          right: pageFormat.marginRight,
          bottom: pageFormat.marginBottom,
        ),
        build: (context) => [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              if (settings.printCompanyLogo) ...[
                if (invoice.logoBytes != null)
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.center,
                    children: [
                      pw.Image(
                        pw.MemoryImage(invoice.logoBytes!),
                        width: 32,
                        height: 32,
                      ),
                    ],
                  )
                else
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.center,
                    children: [
                      pw.Container(
                        width: 32,
                        height: 32,
                        decoration: const pw.BoxDecoration(
                          shape: pw.BoxShape.circle,
                          color: PdfColor.fromInt(0x1F1565C0),
                        ),
                        alignment: pw.Alignment.center,
                        child: pw.Text(
                          business.name.isNotEmpty
                              ? business.name[0].toUpperCase()
                              : 'B',
                          style: thermalStyle(emphasized: true),
                        ),
                      ),
                    ],
                  ),
                pw.SizedBox(height: gapSm),
              ],
              if (settings.printCompanyName) ...[
                pw.Text(
                  business.name,
                  style: thermalStyle(scale: 1.15, emphasized: true),
                  textAlign: pw.TextAlign.center,
                ),
                pw.SizedBox(height: gapXs),
              ],
              if (settings.printAddress &&
                  business.address != null &&
                  business.address!.trim().isNotEmpty) ...[
                pw.Text(
                  business.address!.trim(),
                  style: thermalStyle(),
                  textAlign: pw.TextAlign.center,
                ),
                pw.SizedBox(height: gapXs),
              ],
              if (settings.printGstin &&
                  business.gstin != null &&
                  business.gstin!.trim().isNotEmpty) ...[
                pw.Text(
                  'GSTIN: ${business.gstin!.trim()}',
                  style: thermalStyle(),
                  textAlign: pw.TextAlign.center,
                ),
                pw.SizedBox(height: gapXs),
              ],
              if (settings.printPhone &&
                  business.phone != null &&
                  business.phone!.trim().isNotEmpty)
                pw.Text(
                  'Phone: ${business.phone!.trim()}',
                  style: thermalStyle(),
                  textAlign: pw.TextAlign.center,
                ),
              _thermalSectionDivider(gapBefore: gapLg, gapAfter: gapMd),
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      'No: ${invoice.invoiceNo}',
                      style: thermalStyle(emphasized: true),
                    ),
                  ),
                  pw.Text(
                    _thermalDateFormat.format(invoice.date),
                    style: thermalStyle(scale: 0.95),
                    textAlign: pw.TextAlign.right,
                  ),
                ],
              ),
              if (invoice.customerName != null &&
                  invoice.customerName!.trim().isNotEmpty) ...[
                pw.SizedBox(height: gapMd),
                pw.Text(
                  'BILL TO:',
                  style: thermalStyle(emphasized: true),
                ),
                pw.SizedBox(height: gapXs),
                pw.Text(
                  invoice.customerName!.trim(),
                  style: thermalStyle(),
                ),
              ],
              _thermalSectionDivider(gapBefore: gapMd, gapAfter: gapMd),
              _thermalItemsTable(thermalStyle),
              _thermalSectionDivider(gapBefore: gapMd, gapAfter: gapSm),
              _thermalTotalRow(
                'Sub Total',
                _format(invoice.subtotal),
                thermalStyle(),
              ),
              _thermalTotalRow('Tax', _format(invoice.tax), thermalStyle()),
              _thermalSectionDivider(gapBefore: gapSm, gapAfter: gapSm),
              _thermalTotalRow(
                'Total Amount',
                _format(invoice.total),
                thermalStyle(emphasized: true),
                emphasized: true,
              ),
              if (settings.printBankDetails) ...[
                pw.SizedBox(height: gapLg),
                pw.Text(
                  'Bank: Sample Account\nIFSC: SAMPLE0001',
                  style: thermalStyle(scale: 0.9),
                ),
              ],
              if (settings.printTermsAndConditions &&
                  settings.termsAndConditions.trim().isNotEmpty) ...[
                pw.SizedBox(height: gapLg),
                pw.Text(
                  settings.termsAndConditions.trim(),
                  style: thermalStyle(scale: 0.9),
                  textAlign: pw.TextAlign.center,
                ),
              ],
              pw.SizedBox(
                height: gapLg + settings.extraLinesAtEnd * 4 * PdfPageFormat.mm,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _buildRegular(pw.Document doc) {
    final pageFormat = settings.orientation == RegularOrientation.landscape
        ? PdfPageFormat.a4.landscape
        : PdfPageFormat.a4;
    final bodySize = _invoiceTextSize();
    final companySize = _companyTextSize();

    pw.TextStyle body({bool emphasized = false, PdfColor? color}) =>
        InvoicePdfFonts.style(
          fontSize: bodySize,
          fontWeight: emphasized ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color,
        );

    pw.TextStyle company({
      bool emphasized = false,
      double scale = 1,
      PdfColor? color,
    }) => InvoicePdfFonts.style(
      fontSize: companySize * scale,
      fontWeight: emphasized ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color,
    );

    final hasCustomer =
        invoice.customerName != null && invoice.customerName!.trim().isNotEmpty;

    doc.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        margin: PdfPageProfile.transactionInvoice.pageMargins,
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 8),
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: InvoicePdfTheme.border, width: 0.5),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Thank you for your business.',
                style: InvoicePdfTheme.mutedBody(size: 8),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: InvoicePdfTheme.mutedBody(size: 8),
              ),
            ],
          ),
        ),
        build: (context) => [
          // Accent bar.
          pw.Container(height: 5, color: InvoicePdfTheme.accent),
          pw.SizedBox(height: 14),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (settings.printCompanyLogo) ...[
                if (invoice.logoBytes != null)
                  pw.SizedBox(
                    width: 48,
                    height: 48,
                    child: pw.Image(
                      pw.MemoryImage(invoice.logoBytes!),
                    ),
                  )
                else
                  pw.Container(
                    width: 40,
                    height: 40,
                    decoration: const pw.BoxDecoration(
                      shape: pw.BoxShape.circle,
                      color: InvoicePdfTheme.accentTint,
                    ),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      business.name.isNotEmpty
                          ? business.name[0].toUpperCase()
                          : 'B',
                      style: company(
                        emphasized: true,
                        color: InvoicePdfTheme.accent,
                      ),
                    ),
                  ),
                pw.SizedBox(width: 12),
              ],
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (settings.printCompanyName)
                      pw.Text(
                        business.name,
                        style: company(emphasized: true, scale: 1.35),
                      ),
                    if (settings.printAddress &&
                        business.address != null &&
                        business.address!.trim().isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 3),
                        child: pw.Text(
                          business.address!.trim(),
                          style: body(color: InvoicePdfTheme.muted),
                        ),
                      ),
                    if (settings.printPhone &&
                        business.phone != null &&
                        business.phone!.trim().isNotEmpty)
                      pw.Text(
                        'Phone: ${business.phone!.trim()}',
                        style: body(color: InvoicePdfTheme.muted),
                      ),
                    if (settings.printGstin &&
                        business.gstin != null &&
                        business.gstin!.trim().isNotEmpty)
                      pw.Text(
                        'GSTIN: ${business.gstin!.trim()}',
                        style: body(color: InvoicePdfTheme.muted),
                      ),
                  ],
                ),
              ),
              pw.SizedBox(width: 16),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    invoice.title,
                    style: company(
                      emphasized: true,
                      scale: 1.45,
                      color: InvoicePdfTheme.accent,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    '#${invoice.invoiceNo}',
                    style: body(emphasized: true),
                  ),
                  pw.Text(
                    _regularDateFormat.format(invoice.date),
                    style: body(color: InvoicePdfTheme.muted),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.SizedBox(
            height: 58,
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Expanded(
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(10),
                    decoration: InvoicePdfTheme.cardDecoration(),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          invoice.partyHeading.toUpperCase(),
                          style: InvoicePdfTheme.mutedBody(size: 7.5),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          hasCustomer
                              ? invoice.customerName!.trim()
                              : 'Walk-in Customer',
                          style: body(emphasized: true),
                        ),
                      ],
                    ),
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Expanded(
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(10),
                    decoration: const pw.BoxDecoration(
                      color: InvoicePdfTheme.accentTint,
                      borderRadius: pw.BorderRadius.all(
                        pw.Radius.circular(4),
                      ),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          'TOTAL AMOUNT',
                          style: InvoicePdfTheme.mutedBody(size: 7.5),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          _formatRupee(invoice.total),
                          style: company(
                            emphasized: true,
                            scale: 1.3,
                            color: InvoicePdfTheme.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          _regularItemsTable(body),
          pw.SizedBox(height: 10),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.SizedBox(
              width: 210,
              child: pw.Column(
                children: [
                  _totalRow('Subtotal', _formatRupee(invoice.subtotal), body()),
                  _totalRow('Tax', _formatRupee(invoice.tax), body()),
                  pw.SizedBox(height: 4),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: const pw.BoxDecoration(
                      color: InvoicePdfTheme.accent,
                      borderRadius: pw.BorderRadius.all(pw.Radius.circular(3)),
                    ),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'Grand Total',
                          style: body(
                            emphasized: true,
                            color: PdfColors.white,
                          ),
                        ),
                        pw.Text(
                          _formatRupee(invoice.total),
                          style: body(
                            emphasized: true,
                            color: PdfColors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Text(
            'AMOUNT IN WORDS',
            style: InvoicePdfTheme.mutedBody(size: 7.5),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            PrintAmountWords.fromDouble(invoice.total),
            style: body(emphasized: true),
          ),
          if (settings.printTermsAndConditions &&
              settings.termsAndConditions.trim().isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Text(
              'TERMS & CONDITIONS',
              style: InvoicePdfTheme.mutedBody(size: 7.5),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              settings.termsAndConditions.trim(),
              style: body(color: InvoicePdfTheme.muted),
            ),
          ],
          pw.SizedBox(height: 28),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.SizedBox(
              width: 170,
              child: pw.Column(
                children: [
                  pw.Container(
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(
                        top: pw.BorderSide(color: InvoicePdfTheme.border),
                      ),
                    ),
                    padding: const pw.EdgeInsets.only(top: 5),
                    child: pw.Center(
                      child: pw.Text(
                        'Authorized Signatory',
                        style: InvoicePdfTheme.mutedBody(size: 8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _thermalSectionDivider({
    required double gapBefore,
    required double gapAfter,
  }) {
    return pw.Column(
      children: [
        pw.SizedBox(height: gapBefore),
        pw.Divider(thickness: 0.5),
        pw.SizedBox(height: gapAfter),
      ],
    );
  }

  pw.Widget _thermalItemsTable(
    pw.TextStyle Function({double scale, bool emphasized}) style,
  ) {
    return pw.Table(
      columnWidths: const {
        0: pw.FlexColumnWidth(3),
        1: pw.IntrinsicColumnWidth(),
        2: pw.IntrinsicColumnWidth(),
        3: pw.IntrinsicColumnWidth(),
      },
      children: [
        pw.TableRow(
          children: [
            _thermalCell('Item', style(emphasized: true), isHeader: true),
            _thermalCell(
              'Qty',
              style(emphasized: true),
              align: pw.TextAlign.center,
              isHeader: true,
            ),
            _thermalCell(
              'Rate',
              style(emphasized: true),
              align: pw.TextAlign.right,
              isHeader: true,
            ),
            _thermalCell(
              'Total',
              style(emphasized: true),
              align: pw.TextAlign.right,
              isHeader: true,
            ),
          ],
        ),
        for (final item in invoice.items)
          pw.TableRow(
            children: [
              _thermalCell(item.printName, style(), maxLines: 6),
              _thermalCell(
                '${item.qty}',
                style(),
                align: pw.TextAlign.center,
              ),
              _thermalCell(
                _format(item.rate),
                style(),
                align: pw.TextAlign.right,
              ),
              _thermalCell(
                _format(item.amount),
                style(),
                align: pw.TextAlign.right,
              ),
            ],
          ),
      ],
    );
  }

  pw.Widget _thermalCell(
    String text,
    pw.TextStyle style, {
    pw.TextAlign align = pw.TextAlign.left,
    int? maxLines,
    bool isHeader = false,
  }) {
    return pw.Padding(
      padding: pw.EdgeInsets.fromLTRB(
        0,
        isHeader ? 4 : 5,
        align == pw.TextAlign.right ? 1 : 0,
        isHeader ? 6 : 5,
      ),
      child: pw.Text(
        text,
        style: style,
        textAlign: align,
        maxLines: maxLines,
      ),
    );
  }

  pw.Widget _thermalTotalRow(
    String label,
    String value,
    pw.TextStyle style, {
    bool emphasized = false,
  }) {
    return pw.Padding(
      padding: pw.EdgeInsets.only(
        right: 1,
        top: emphasized ? 4 : 3,
        bottom: emphasized ? 4 : 3,
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Text(label, style: style),
          ),
          pw.Text(value, style: style, textAlign: pw.TextAlign.right),
        ],
      ),
    );
  }

  pw.Widget _regularItemsTable(
    pw.TextStyle Function({bool emphasized, PdfColor? color}) style,
  ) {
    pw.Widget cell(
      String text, {
      pw.TextAlign align = pw.TextAlign.left,
      bool header = false,
      int? maxLines,
    }) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: pw.Text(
        text,
        textAlign: align,
        maxLines: maxLines,
        style: header
            ? style(emphasized: true, color: InvoicePdfTheme.accent).copyWith(
                fontSize: 8.5,
              )
            : style(),
      ),
    );

    return pw.Table(
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(
          color: InvoicePdfTheme.border,
          width: 0.5,
        ),
        bottom: pw.BorderSide(color: InvoicePdfTheme.border, width: 0.5),
      ),
      columnWidths: const {
        0: pw.FixedColumnWidth(26),
        1: pw.FlexColumnWidth(4),
        2: pw.FlexColumnWidth(1),
        3: pw.FlexColumnWidth(1.6),
        4: pw.FlexColumnWidth(1.8),
      },
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: InvoicePdfTheme.accentTint),
          children: [
            cell('#', align: pw.TextAlign.center, header: true),
            cell('ITEM', header: true),
            cell('QTY', align: pw.TextAlign.center, header: true),
            cell('RATE', align: pw.TextAlign.right, header: true),
            cell('AMOUNT', align: pw.TextAlign.right, header: true),
          ],
        ),
        for (var i = 0; i < invoice.items.length; i++)
          pw.TableRow(
            verticalAlignment: pw.TableCellVerticalAlignment.middle,
            children: [
              cell('${i + 1}', align: pw.TextAlign.center),
              cell(invoice.items[i].printName, maxLines: 6),
              cell(
                _formatQty(invoice.items[i].qty),
                align: pw.TextAlign.center,
              ),
              cell(
                _formatRupee(invoice.items[i].rate),
                align: pw.TextAlign.right,
              ),
              cell(
                _formatRupee(invoice.items[i].amount),
                align: pw.TextAlign.right,
              ),
            ],
          ),
      ],
    );
  }

  pw.Widget _totalRow(
    String label,
    String value,
    pw.TextStyle style,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text(value, style: style),
        ],
      ),
    );
  }

  PdfPageFormat _thermalPageFormat() => thermalReceiptPdfFormat(
    size: settings.thermalPageSize,
    heightMm: estimateThermalReceiptHeightMm(
      settings: settings,
      itemCount: invoice.items.length,
      customerName: invoice.customerName,
    ),
  );

  double _thermalBaseFontSize() {
    final scale = switch (settings.thermalPageSize) {
      ThermalPageSize.twoInch => 0.9,
      ThermalPageSize.threeInch => 1.0,
      ThermalPageSize.fourInch => 1.12,
    };
    return 9.5 * scale;
  }

  double _invoiceTextSize() => switch (settings.invoiceTextSize) {
    PrintTextSize.small => 8,
    PrintTextSize.medium => 10,
    PrintTextSize.large => 12,
  };

  double _companyTextSize() => switch (settings.companyTextSize) {
    PrintTextSize.small => 8,
    PrintTextSize.medium => 10,
    PrintTextSize.large => 12,
  };

  String _format(double value) => _currency.format(value);

  String _formatRupee(double value) => _rupee.format(value);

  String _formatQty(num value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();
}
