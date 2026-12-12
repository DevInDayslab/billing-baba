import 'dart:math' as math;

import 'package:barcode/barcode.dart';
import 'package:billing_baba/features/utilities/models/barcode_label_entry.dart';
import 'package:pdf/pdf.dart';

/// Width of one printer dot on a 203 dpi label or receipt printer.
const _dotMm = 25.4 / 203;

/// Narrowest bar that office printers and hand scanners handle reliably.
const _minSheetModuleMm = 0.25;
const _maxSheetModuleMm = 0.5;
const _minDots = 2;
const _maxDots = 5;

/// Blank space required on each side of a Code128, in bar widths.
const _quietModules = 10;

const _minBarHeightMm = 6.0;
const _minFontSize = 5.0;
const _headerFontSize = 7.0;
const _codeFontSize = 7.0;
const _lineFontSize = 6.0;

/// Spare height: the PDF column silently drops its last row if rounding puts
/// the content a hair over the space available.
const _heightSlack = 0.5;

/// How one entry is drawn on one label size. Lengths are PDF points.
///
/// The PDF builder and the on-screen preview both draw from this, so the
/// preview matches the print.
class BarcodeLabelFit {
  const BarcodeLabelFit({
    required this.padding,
    required this.header,
    required this.lines,
    required this.droppedLines,
    required this.showBarcode,
    required this.moduleWidthMm,
    required this.barWidth,
    required this.barHeight,
    required this.headerFontSize,
    required this.codeFontSize,
    required this.lineFontSize,
    this.problem,
  });

  /// Height of a single text row for a font size.
  static double rowHeight(double fontSize) => fontSize * 1.2;

  /// Space above and below the bars.
  static const barGap = 1.0;

  final double padding;
  final String header;
  final List<String> lines;

  /// Text rows left out because the label is too small.
  final int droppedLines;
  final bool showBarcode;
  final double moduleWidthMm;
  final double barWidth;
  final double barHeight;
  final double headerFontSize;
  final double codeFontSize;
  final double lineFontSize;

  /// Why this label must not be printed, or null when it is fine.
  final String? problem;

  double get contentHeight =>
      (header.isEmpty ? 0 : rowHeight(headerFontSize)) +
      (showBarcode ? barHeight + barGap * 2 + rowHeight(codeFontSize) : 0) +
      lines.length * rowHeight(lineFontSize);
}

/// Fits [entry] onto one label of [layout].
BarcodeLabelFit fitBarcodeLabel({
  required BarcodeLabelEntry entry,
  required BarcodeLabelLayout layout,
}) {
  const mm = PdfPageFormat.mm;
  final paddingMm = (layout.heightMm * 0.04).clamp(0.8, 1.5);
  final availableHeight = (layout.heightMm - paddingMm * 2) * mm - _heightSlack;
  final code = entry.itemCode.trim();

  String? problem;
  var showBarcode = !entry.noBarcode && code.isNotEmpty;
  var moduleMm = 0.0;
  var barWidth = 0.0;

  if (showBarcode) {
    final modules = _moduleCount(code);
    if (modules == null) {
      problem = 'Item code "$code" cannot be encoded as a barcode.';
    } else {
      final widest =
          (layout.widthMm - paddingMm * 2) / (modules + _quietModules * 2);
      if (layout.media == BarcodeMedia.a4Sheet) {
        moduleMm = math.min(widest, _maxSheetModuleMm);
        if (moduleMm < _minSheetModuleMm) moduleMm = 0;
      } else {
        final dots = math.min((widest / _dotMm + 1e-9).floor(), _maxDots);
        moduleMm = dots < _minDots ? 0 : dots * _dotMm;
      }
      if (moduleMm == 0) {
        problem =
            'Item code "$code" is too long for this label. '
            'Pick a wider size or a shorter code.';
      }
      barWidth = moduleMm * modules * mm;
    }
    showBarcode = problem == null;
  }

  var header = entry.header.trim();
  final lines = [
    entry.line1,
    entry.line2,
    entry.line3,
    entry.line4,
  ].map((line) => line.trim()).where((line) => line.isNotEmpty).toList();

  final preferred = math
      .min(layout.heightMm / 25, layout.widthMm / 50)
      .clamp(0.85, 2.0);
  const smallest = _minFontSize / _headerFontSize;
  const minBarHeight = _minBarHeightMm * mm;

  double font(double base, double scale) =>
      math.max(_minFontSize, base * scale);

  double textHeight(double scale) =>
      (header.isEmpty
          ? 0
          : BarcodeLabelFit.rowHeight(font(_headerFontSize, scale))) +
      (showBarcode
          ? BarcodeLabelFit.rowHeight(font(_codeFontSize, scale)) +
                BarcodeLabelFit.barGap * 2
          : 0) +
      lines.length * BarcodeLabelFit.rowHeight(font(_lineFontSize, scale));

  // Shrink the text first; only then drop rows, lowest line first.
  var scale = preferred;
  var dropped = 0;
  while (textHeight(scale) + (showBarcode ? minBarHeight : 0) >
      availableHeight) {
    if (scale > smallest) {
      scale = math.max(smallest, scale - 0.05);
      continue;
    }
    if (lines.isNotEmpty) {
      lines.removeLast();
    } else if (header.isNotEmpty) {
      header = '';
    } else {
      problem ??= 'This label is too small for a scannable barcode.';
      showBarcode = false;
      barWidth = 0;
      break;
    }
    dropped++;
    scale = preferred;
  }

  final barHeight = showBarcode
      ? math.min(
          math.max(minBarHeight, layout.heightMm * 0.45 * mm),
          availableHeight - textHeight(scale),
        )
      : 0.0;

  return BarcodeLabelFit(
    padding: paddingMm * mm,
    header: header,
    lines: lines,
    droppedLines: dropped,
    showBarcode: showBarcode,
    moduleWidthMm: moduleMm,
    barWidth: barWidth,
    barHeight: barHeight,
    headerFontSize: font(_headerFontSize, scale),
    codeFontSize: font(_codeFontSize, scale),
    lineFontSize: font(_lineFontSize, scale),
    problem: problem,
  );
}

/// Number of bar widths in the Code128 for [data], or null if not encodable.
int? _moduleCount(String data) {
  if (data.codeUnits.any((unit) => unit > 127)) return null;
  const probeWidth = 100000.0;
  final narrowest = Barcode.code128()
      .make(data, width: probeWidth, height: 1)
      .whereType<BarcodeBar>()
      .map((bar) => bar.width)
      .reduce(math.min);
  return (probeWidth / narrowest).round();
}
