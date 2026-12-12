import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';

/// What the labels are printed on.
enum BarcodeMedia { a4Sheet, labelRoll, receiptRoll }

/// One label size and how it is arranged on its page.
///
/// A4 sheets have a fixed grid; rolls print one row of labels per page.
@immutable
class BarcodeLabelLayout {
  const BarcodeLabelLayout._({
    required this.id,
    required this.media,
    required this.name,
    required this.widthMm,
    required this.heightMm,
    this.across = 1,
    this.down = 1,
    this.gapXMm = 0,
    this.gapYMm = 0,
    this.marginLeftMm = 0,
    this.marginTopMm = 0,
  });

  final String id;
  final BarcodeMedia media;

  /// Short name shown in the size menu.
  final String name;
  final double widthMm;
  final double heightMm;
  final int across;
  final int down;
  final double gapXMm;
  final double gapYMm;
  final double marginLeftMm;
  final double marginTopMm;

  static const maxWidthMm = 210.0;
  static const maxHeightMm = 297.0;
  static const minWidthMm = 15.0;
  static const minHeightMm = 10.0;
  static const maxAcross = 4;
  static const maxGapMm = 10.0;

  static const a4x44 = BarcodeLabelLayout._(
    id: 'a4_44',
    media: BarcodeMedia.a4Sheet,
    name: '50×25 mm · 44 per sheet',
    widthMm: 50,
    heightMm: 25,
    across: 4,
    down: 11,
    gapXMm: 1,
    gapYMm: 1,
    marginLeftMm: 3.5,
    marginTopMm: 6,
  );

  static const defaultLayout = a4x44;

  static const presets = <BarcodeLabelLayout>[
    BarcodeLabelLayout._(
      id: 'roll_50x25',
      media: BarcodeMedia.labelRoll,
      name: '50×25 mm',
      widthMm: 50,
      heightMm: 25,
    ),
    BarcodeLabelLayout._(
      id: 'roll_38x25_2',
      media: BarcodeMedia.labelRoll,
      name: '38×25 mm · 2 across',
      widthMm: 38,
      heightMm: 25,
      across: 2,
      gapXMm: 2,
    ),
    BarcodeLabelLayout._(
      id: 'roll_100x50',
      media: BarcodeMedia.labelRoll,
      name: '100×50 mm',
      widthMm: 100,
      heightMm: 50,
    ),
    BarcodeLabelLayout._(
      id: 'a4_65',
      media: BarcodeMedia.a4Sheet,
      name: '38×21 mm · 65 per sheet',
      widthMm: 38.1,
      heightMm: 21.2,
      across: 5,
      down: 13,
      gapXMm: 2.5,
      marginLeftMm: 4.75,
      marginTopMm: 10.7,
    ),
    BarcodeLabelLayout._(
      id: 'a4_48',
      media: BarcodeMedia.a4Sheet,
      name: '48×24 mm · 48 per sheet',
      widthMm: 48,
      heightMm: 24,
      across: 4,
      down: 12,
      marginLeftMm: 9,
      marginTopMm: 4.5,
    ),
    a4x44,
    BarcodeLabelLayout._(
      id: 'a4_24',
      media: BarcodeMedia.a4Sheet,
      name: '64×34 mm · 24 per sheet',
      widthMm: 64,
      heightMm: 34,
      across: 3,
      down: 8,
      gapXMm: 2,
      marginLeftMm: 7,
      marginTopMm: 12.5,
    ),
    // Receipt rolls: the label is the printable width, centred on the paper.
    BarcodeLabelLayout._(
      id: 'receipt_58',
      media: BarcodeMedia.receiptRoll,
      name: '58 mm',
      widthMm: 48,
      heightMm: 30,
      marginLeftMm: 5,
    ),
    BarcodeLabelLayout._(
      id: 'receipt_80',
      media: BarcodeMedia.receiptRoll,
      name: '80 mm',
      widthMm: 72,
      heightMm: 30,
      marginLeftMm: 4,
    ),
  ];

  /// A user-entered roll size, or null when it cannot be printed.
  static BarcodeLabelLayout? custom({
    required double widthMm,
    required double heightMm,
    int across = 1,
    double gapMm = 0,
  }) {
    final valid =
        widthMm >= minWidthMm &&
        widthMm <= maxWidthMm &&
        heightMm >= minHeightMm &&
        heightMm <= maxHeightMm &&
        across >= 1 &&
        across <= maxAcross &&
        gapMm >= 0 &&
        gapMm <= maxGapMm &&
        widthMm * across + gapMm * (across - 1) <= maxWidthMm;
    if (!valid) return null;

    final size = '${_mm(widthMm)}×${_mm(heightMm)} mm';
    return BarcodeLabelLayout._(
      id: 'custom',
      media: BarcodeMedia.labelRoll,
      name: across > 1 ? '$size · $across across' : size,
      widthMm: widthMm,
      heightMm: heightMm,
      across: across,
      gapXMm: across > 1 ? gapMm : 0,
    );
  }

  static String _mm(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();

  bool get isCustom => id == 'custom';

  String get mediaLabel => switch (media) {
    BarcodeMedia.a4Sheet => 'A4',
    BarcodeMedia.labelRoll => 'Label roll',
    BarcodeMedia.receiptRoll => 'Receipt roll',
  };

  /// Full description, e.g. `A4 · 50×25 mm · 44 per sheet`.
  String get label => '$mediaLabel · $name';

  String get printerLabel => switch (media) {
    BarcodeMedia.a4Sheet => 'A4 Printer',
    BarcodeMedia.labelRoll => 'Label Printer',
    BarcodeMedia.receiptRoll => 'Receipt Printer',
  };

  int get labelsPerPage => across * down;

  PdfPageFormat get pageFormat => switch (media) {
    BarcodeMedia.a4Sheet => PdfPageFormat.a4,
    BarcodeMedia.labelRoll || BarcodeMedia.receiptRoll => PdfPageFormat(
      (marginLeftMm * 2 + widthMm * across + gapXMm * (across - 1)) *
          PdfPageFormat.mm,
      heightMm * PdfPageFormat.mm,
    ),
  };

  double leftMm(int column) => marginLeftMm + column * (widthMm + gapXMm);

  double topMm(int row) => marginTopMm + row * (heightMm + gapYMm);

  String encode() =>
      isCustom ? 'custom:$widthMm:$heightMm:$across:$gapXMm' : id;

  /// Reads [encode]'s output; anything unrecognised gives [defaultLayout].
  static BarcodeLabelLayout decode(String? value) {
    for (final preset in presets) {
      if (preset.id == value) return preset;
    }
    final parts = value?.split(':') ?? const <String>[];
    if (parts.length != 5 || parts.first != 'custom') return defaultLayout;
    final width = double.tryParse(parts[1]);
    final height = double.tryParse(parts[2]);
    final across = int.tryParse(parts[3]);
    final gap = double.tryParse(parts[4]);
    if (width == null || height == null || across == null || gap == null) {
      return defaultLayout;
    }
    return custom(
          widthMm: width,
          heightMm: height,
          across: across,
          gapMm: gap,
        ) ??
        defaultLayout;
  }

  @override
  bool operator ==(Object other) =>
      other is BarcodeLabelLayout && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;
}
