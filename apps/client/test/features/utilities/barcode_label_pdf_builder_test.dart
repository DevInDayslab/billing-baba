import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:billing_baba/features/utilities/application/barcode_label_fit.dart';
import 'package:billing_baba/features/utilities/application/barcode_label_pdf_builder.dart';
import 'package:billing_baba/features/utilities/models/barcode_label_entry.dart';
import 'package:flutter_test/flutter_test.dart';

BarcodeLabelEntry _entry({
  int count = 1,
  String code = '8901234567890',
  String header = 'Store',
  bool noBarcode = false,
}) => BarcodeLabelEntry(
  itemName: 'Widget',
  itemCode: code,
  labelCount: count,
  header: header,
  line1: 'Line 1',
  noBarcode: noBarcode,
);

int _pageCount(Uint8List bytes) => RegExp(
  r'/Type\s*/Page(?![a-zA-Z])',
).allMatches(latin1.decode(bytes)).length;

/// All page drawing commands, decompressed.
String _content(Uint8List bytes) {
  final streams = RegExp(r'stream\r?\n([\s\S]*?)\r?\n?endstream');
  return streams.allMatches(latin1.decode(bytes)).map((match) {
    final data = latin1.encode(match.group(1)!);
    try {
      return latin1.decode(zlib.decode(data));
    } on FormatException {
      return latin1.decode(data);
    }
  }).join();
}

BarcodeLabelLayout _byId(String id) =>
    BarcodeLabelLayout.presets.firstWhere((layout) => layout.id == id);

void main() {
  test('builds every preset, with and without a barcode', () async {
    for (final layout in BarcodeLabelLayout.presets) {
      final bytes = await BarcodeLabelPdfBuilder.build(
        entries: [_entry(count: 2), _entry(noBarcode: true)],
        layout: layout,
      );
      expect(String.fromCharCodes(bytes.take(4)), '%PDF', reason: layout.id);
    }
  });

  test('pages follow the labels each page holds', () async {
    Future<int> pages(String id, int count) async => _pageCount(
      await BarcodeLabelPdfBuilder.build(
        entries: [_entry(count: count)],
        layout: _byId(id),
      ),
    );

    expect(await pages('a4_44', 45), 2);
    expect(await pages('roll_50x25', 3), 3);
    expect(await pages('roll_38x25_2', 3), 2);
  });

  test('a very long header still builds', () async {
    final bytes = await BarcodeLabelPdfBuilder.build(
      entries: [_entry(header: 'Very long shop name ' * 20)],
      layout: _byId('roll_38x25_2'),
    );
    expect(bytes, isNotEmpty);
  });

  test('refuses to print a barcode that would not scan', () {
    expect(
      BarcodeLabelPdfBuilder.build(
        entries: [_entry(code: 'A' * 60)],
        layout: _byId('roll_38x25_2'),
      ),
      throwsA(isA<BarcodeLabelFitException>()),
    );
  });

  test('every row that fits is actually drawn', () async {
    for (final layout in BarcodeLabelLayout.presets) {
      final entry = BarcodeLabelEntry(
        itemName: 'Widget',
        itemCode: '8901234567890',
        labelCount: 1,
        header: 'Store',
        line1: 'first',
        line2: 'second',
        line3: 'third',
        line4: 'fourth',
      );
      final fit = fitBarcodeLabel(entry: entry, layout: layout);
      final content = _content(
        await BarcodeLabelPdfBuilder.build(entries: [entry], layout: layout),
      );

      for (final line in fit.lines) {
        expect(content, contains(line), reason: '${layout.id} $line');
      }
    }
  });
}
