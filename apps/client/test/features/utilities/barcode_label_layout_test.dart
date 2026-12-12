import 'package:billing_baba/features/utilities/models/barcode_label_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

BarcodeLabelLayout _byId(String id) =>
    BarcodeLabelLayout.presets.firstWhere((layout) => layout.id == id);

void main() {
  test('A4 presets hold the advertised number of labels', () {
    expect(_byId('a4_44').labelsPerPage, 44);
    expect(_byId('a4_65').labelsPerPage, 65);
    expect(_byId('a4_48').labelsPerPage, 48);
    expect(_byId('a4_24').labelsPerPage, 24);
    expect(BarcodeLabelLayout.defaultLayout.id, 'a4_44');
  });

  test('every label of every preset lies inside its page', () {
    for (final layout in BarcodeLabelLayout.presets) {
      final pageWidth = layout.pageFormat.width / PdfPageFormat.mm;
      final pageHeight = layout.pageFormat.height / PdfPageFormat.mm;
      expect(
        layout.leftMm(layout.across - 1) + layout.widthMm,
        lessThanOrEqualTo(pageWidth + 0.01),
        reason: layout.id,
      );
      expect(
        layout.topMm(layout.down - 1) + layout.heightMm,
        lessThanOrEqualTo(pageHeight + 0.01),
        reason: layout.id,
      );
    }
  });

  test('roll pages are one row of labels', () {
    final twoAcross = _byId('roll_38x25_2');
    expect(twoAcross.pageFormat.width / PdfPageFormat.mm, closeTo(78, 0.01));
    expect(twoAcross.pageFormat.height / PdfPageFormat.mm, closeTo(25, 0.01));
    expect(twoAcross.labelsPerPage, 2);

    final receipt = _byId('receipt_58');
    expect(receipt.widthMm, 48);
    expect(receipt.pageFormat.width / PdfPageFormat.mm, closeTo(58, 0.01));
  });

  test('custom sizes that cannot be printed are rejected', () {
    BarcodeLabelLayout? custom(double width, double height, int across) =>
        BarcodeLabelLayout.custom(
          widthMm: width,
          heightMm: height,
          across: across,
          gapMm: 2,
        );

    expect(custom(40, 30, 2), isNotNull);
    expect(custom(0, 30, 1), isNull);
    expect(custom(40, 0, 1), isNull);
    expect(custom(150, 30, 2), isNull);
    expect(custom(double.nan, 30, 1), isNull);
  });

  test('saved sizes round trip and junk falls back to the default', () {
    final custom = BarcodeLabelLayout.custom(
      widthMm: 40,
      heightMm: 30,
      across: 2,
      gapMm: 3,
    )!;

    expect(BarcodeLabelLayout.decode(custom.encode()), custom);
    expect(
      BarcodeLabelLayout.decode(_byId('receipt_80').encode()),
      _byId('receipt_80'),
    );
    for (final junk in [null, '', 'nope', 'custom:a:b:c:d', 'custom:1']) {
      expect(
        BarcodeLabelLayout.decode(junk),
        BarcodeLabelLayout.defaultLayout,
        reason: '$junk',
      );
    }
  });
}
