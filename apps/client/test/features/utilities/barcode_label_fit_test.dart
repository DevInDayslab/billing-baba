import 'package:billing_baba/features/utilities/application/barcode_label_fit.dart';
import 'package:billing_baba/features/utilities/models/barcode_label_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

BarcodeLabelLayout _byId(String id) =>
    BarcodeLabelLayout.presets.firstWhere((layout) => layout.id == id);

BarcodeLabelEntry _entry({
  String code = '8901234567890',
  bool full = false,
  bool noBarcode = false,
}) => BarcodeLabelEntry(
  itemName: 'Widget',
  itemCode: code,
  labelCount: 1,
  header: 'Sharma General Store',
  line1: 'Widget',
  line2: full ? 'Rs.120.00' : '',
  line3: full ? 'Batch 7' : '',
  line4: full ? 'MRP: Rs.150.00' : '',
  noBarcode: noBarcode,
);

void main() {
  test('a 13 digit code fits common labels with a quiet zone', () {
    for (final id in ['a4_44', 'roll_50x25', 'roll_38x25_2', 'receipt_58']) {
      final layout = _byId(id);
      final fit = fitBarcodeLabel(entry: _entry(), layout: layout);

      expect(fit.problem, isNull, reason: id);
      final quiet = (layout.widthMm * PdfPageFormat.mm - fit.barWidth) / 2;
      expect(
        quiet,
        greaterThanOrEqualTo(10 * fit.moduleWidthMm * PdfPageFormat.mm - 0.01),
        reason: id,
      );
    }
  });

  test('label printer bars are whole dots, at least two', () {
    for (final layout in BarcodeLabelLayout.presets) {
      if (layout.media == BarcodeMedia.a4Sheet) continue;
      final fit = fitBarcodeLabel(entry: _entry(), layout: layout);
      final dots = fit.moduleWidthMm / (25.4 / 203);

      expect(dots, closeTo(dots.roundToDouble(), 0.0001), reason: layout.id);
      expect(dots, greaterThanOrEqualTo(2), reason: layout.id);
    }
  });

  test('wider labels get wider bars and bigger text', () {
    final small = fitBarcodeLabel(
      entry: _entry(),
      layout: _byId('roll_50x25'),
    );
    final large = fitBarcodeLabel(
      entry: _entry(),
      layout: _byId('roll_100x50'),
    );

    expect(large.barWidth, greaterThan(small.barWidth));
    expect(large.barHeight, greaterThan(small.barHeight));
    expect(large.lineFontSize, greaterThan(small.lineFontSize));
  });

  test('a code that cannot be scannable is reported', () {
    final tooLong = fitBarcodeLabel(
      entry: _entry(code: 'A' * 60),
      layout: _byId('roll_38x25_2'),
    );
    expect(tooLong.problem, contains('too long'));
    expect(tooLong.showBarcode, isFalse);

    final unsupported = fitBarcodeLabel(
      entry: _entry(code: 'कोड12'),
      layout: _byId('roll_50x25'),
    );
    expect(unsupported.problem, contains('cannot be encoded'));
  });

  test('crowded labels drop lines from the bottom', () {
    final fit = fitBarcodeLabel(
      entry: _entry(full: true),
      layout: BarcodeLabelLayout.custom(widthMm: 40, heightMm: 15)!,
    );

    expect(fit.problem, isNull);
    expect(fit.droppedLines, greaterThan(0));
    expect(fit.lines, isNot(contains('MRP: Rs.150.00')));
    if (fit.lines.isNotEmpty) expect(fit.lines.first, 'Widget');
  });

  test('content never exceeds the label height', () {
    for (final layout in BarcodeLabelLayout.presets) {
      for (final noBarcode in [false, true]) {
        final fit = fitBarcodeLabel(
          entry: _entry(full: true, noBarcode: noBarcode),
          layout: layout,
        );
        expect(
          fit.contentHeight + fit.padding * 2,
          lessThanOrEqualTo(layout.heightMm * PdfPageFormat.mm + 0.01),
          reason: layout.id,
        );
      }
    }
  });
}
