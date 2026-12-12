import 'dart:math' as math;

import 'package:barcode/barcode.dart';
import 'package:billing_baba/features/utilities/application/barcode_label_fit.dart';
import 'package:billing_baba/features/utilities/models/barcode_label_entry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:pdf/pdf.dart';

const _maxPreviewWidth = 260.0;
const _maxPreviewHeight = 220.0;

/// One label drawn to the shape of the chosen size, as it will print.
class BarcodeLabelPreview extends StatelessWidget {
  const BarcodeLabelPreview({
    required this.layout,
    required this.header,
    required this.itemCode,
    required this.line1,
    required this.line2,
    required this.line3,
    required this.line4,
    this.showBarcode = true,
    super.key,
  });

  final BarcodeLabelLayout layout;
  final String header;
  final String itemCode;
  final String line1;
  final String line2;
  final String line3;
  final String line4;
  final bool showBarcode;

  @override
  Widget build(BuildContext context) {
    // Sample text only while nothing is typed, so it never crowds out or
    // shrinks what the user entered.
    final isSample = [
      header,
      itemCode,
      line1,
      line2,
      line3,
      line4,
    ].every((text) => text.trim().isEmpty);
    final entry = BarcodeLabelEntry(
      itemName: '',
      itemCode: isSample ? '123456789012' : itemCode,
      labelCount: 1,
      header: isSample ? 'Header' : header,
      line1: isSample ? 'Line 1' : line1,
      line2: isSample ? 'Line 2' : line2,
      line3: line3,
      line4: line4,
      noBarcode: !showBarcode,
    );
    final fit = fitBarcodeLabel(entry: entry, layout: layout);
    final size = Size(
      layout.widthMm * PdfPageFormat.mm,
      layout.heightMm * PdfPageFormat.mm,
    );
    final color = isSample ? const Color(0xFF9E9E9E) : const Color(0xFF212121);

    Widget row(String text, double fontSize, {FontStyle? style, bool? bold}) {
      return SizedBox(
        width: size.width - fit.padding * 2,
        height: BarcodeLabelFit.rowHeight(fontSize),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            text,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontSize: fontSize,
              height: 1.1,
              color: color,
              fontStyle: style,
              fontWeight: bold ?? false ? FontWeight.w700 : null,
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = math.min(
          math.min(constraints.maxWidth, _maxPreviewWidth) / size.width,
          _maxPreviewHeight / size.height,
        );
        return Container(
          key: const ValueKey('barcode-label-preview'),
          width: size.width * scale,
          height: size.height * scale,
          foregroundDecoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFE0E0E0)),
            borderRadius: BorderRadius.circular(6),
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Color(0x0F000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: FittedBox(
            child: SizedBox.fromSize(
              size: size,
              child: Padding(
                padding: EdgeInsets.all(fit.padding),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (fit.header.isNotEmpty)
                      row(
                        fit.header,
                        fit.headerFontSize,
                        style: FontStyle.italic,
                      ),
                    if (fit.showBarcode) ...[
                      const SizedBox(height: BarcodeLabelFit.barGap),
                      SizedBox(
                        width: fit.barWidth,
                        height: fit.barHeight,
                        child: SvgPicture.string(
                          Barcode.code128().toSvg(
                            entry.itemCode.trim(),
                            width: fit.barWidth,
                            height: fit.barHeight,
                            drawText: false,
                          ),
                          fit: BoxFit.fill,
                          colorFilter: isSample
                              ? const ColorFilter.mode(
                                  Color(0xFFBDBDBD),
                                  BlendMode.srcIn,
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: BarcodeLabelFit.barGap),
                      row(
                        isSample ? 'Item Code' : entry.itemCode.trim(),
                        fit.codeFontSize,
                        bold: true,
                      ),
                    ],
                    for (final line in fit.lines) row(line, fit.lineFontSize),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
