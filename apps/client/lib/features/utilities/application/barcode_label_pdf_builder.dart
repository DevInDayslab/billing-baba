import 'dart:typed_data';

import 'package:barcode/barcode.dart';
import 'package:billing_baba/features/utilities/application/barcode_label_fit.dart';
import 'package:billing_baba/features/utilities/models/barcode_label_entry.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// A label that cannot be printed legibly at the chosen size.
class BarcodeLabelFitException implements Exception {
  const BarcodeLabelFitException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Builds print-ready PDF pages for barcode labels.
class BarcodeLabelPdfBuilder {
  const BarcodeLabelPdfBuilder._();

  static Future<Uint8List> build({
    required List<BarcodeLabelEntry> entries,
    required BarcodeLabelLayout layout,
  }) async {
    final labels = <(BarcodeLabelEntry, BarcodeLabelFit)>[];
    for (final entry in entries) {
      final fit = fitBarcodeLabel(entry: entry, layout: layout);
      if (fit.problem != null) throw BarcodeLabelFitException(fit.problem!);
      for (var i = 0; i < entry.labelCount; i++) {
        labels.add((entry, fit));
      }
    }

    final doc = pw.Document();
    if (labels.isEmpty) {
      doc.addPage(
        pw.Page(
          pageFormat: layout.pageFormat,
          build: (_) => pw.Center(child: pw.Text('No labels selected')),
        ),
      );
      return doc.save();
    }

    const mm = PdfPageFormat.mm;
    final perPage = layout.labelsPerPage;
    for (var start = 0; start < labels.length; start += perPage) {
      final page = labels.skip(start).take(perPage).toList();
      doc.addPage(
        pw.Page(
          pageFormat: layout.pageFormat,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Stack(
            children: [
              for (var i = 0; i < page.length; i++)
                pw.Positioned(
                  left: layout.leftMm(i % layout.across) * mm,
                  top: layout.topMm(i ~/ layout.across) * mm,
                  child: _labelWidget(page[i].$1, page[i].$2, layout),
                ),
            ],
          ),
        ),
      );
    }

    return doc.save();
  }

  static pw.Widget _labelWidget(
    BarcodeLabelEntry entry,
    BarcodeLabelFit fit,
    BarcodeLabelLayout layout,
  ) {
    final width = layout.widthMm * PdfPageFormat.mm;
    final textWidth = width - fit.padding * 2;

    pw.Widget row(String text, double size, {pw.TextStyle? style}) {
      return pw.SizedBox(
        width: textWidth,
        height: BarcodeLabelFit.rowHeight(size),
        child: pw.FittedBox(
          fit: pw.BoxFit.scaleDown,
          child: pw.Text(
            text,
            maxLines: 1,
            softWrap: false,
            style: (style ?? const pw.TextStyle()).copyWith(fontSize: size),
          ),
        ),
      );
    }

    return pw.Container(
      width: width,
      height: layout.heightMm * PdfPageFormat.mm,
      padding: pw.EdgeInsets.all(fit.padding),
      // Sheets get a faint cut guide; on rolls it would print as a box.
      decoration: layout.media == BarcodeMedia.a4Sheet
          ? pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300, width: 0.3),
            )
          : null,
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          if (fit.header.isNotEmpty)
            row(
              fit.header,
              fit.headerFontSize,
              style: pw.TextStyle(fontStyle: pw.FontStyle.italic),
            ),
          if (fit.showBarcode) ...[
            pw.SizedBox(height: BarcodeLabelFit.barGap),
            pw.BarcodeWidget(
              barcode: Barcode.code128(),
              data: entry.itemCode.trim(),
              width: fit.barWidth,
              height: fit.barHeight,
              drawText: false,
            ),
            pw.SizedBox(height: BarcodeLabelFit.barGap),
            row(
              entry.itemCode.trim(),
              fit.codeFontSize,
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
          ],
          for (final line in fit.lines) row(line, fit.lineFontSize),
        ],
      ),
    );
  }
}
