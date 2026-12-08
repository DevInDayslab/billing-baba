import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// One aligned "label ........ value" line on the share card.
typedef ShareCardRow = ({String label, String value});

/// Renders a single PNG with the item image on top and the selected details
/// below in aligned label / value rows, so image and details travel together
/// as one message.
abstract final class InventoryShareCardRenderer {
  static const _width = 900.0;
  static const _pad = 44.0;
  static const _contentWidth = _width - _pad * 2;
  static const _imageMaxHeight = 560.0;

  static const _ink = Color(0xFF1F2933);
  static const _muted = Color(0xFF6B7280);
  static const _line = Color(0xFFE5E7EB);
  static const _imageBackdrop = Color(0xFFF3F4F6);

  static Future<Uint8List> render({
    required String? title,
    required List<ShareCardRow> rows,
    Uint8List? imageBytes,
    String? footer,
  }) async {
    ui.Image? image;
    if (imageBytes != null) {
      try {
        final codec = await ui.instantiateImageCodec(imageBytes);
        image = (await codec.getNextFrame()).image;
      } on Object {
        image = null;
      }
    }

    final titlePainter = title == null || title.trim().isEmpty
        ? null
        : _painter(
            title.trim(),
            const TextStyle(
              color: _ink,
              fontSize: 44,
              fontWeight: FontWeight.w700,
            ),
            _contentWidth,
          );

    // Row layout: label on the left, value right-aligned in the remaining width.
    const labelStyle = TextStyle(color: _muted, fontSize: 30);
    const valueStyle = TextStyle(
      color: _ink,
      fontSize: 30,
      fontWeight: FontWeight.w600,
    );
    final labelWidth = _contentWidth * 0.42;
    final valueWidth = _contentWidth - labelWidth - 24;
    final laidOut = [
      for (final row in rows)
        (
          label: _painter(row.label, labelStyle, labelWidth),
          value: _painter(
            row.value,
            valueStyle,
            valueWidth,
            align: TextAlign.right,
          ),
        ),
    ];
    const rowPadV = 18.0;
    final footerPainter = footer == null
        ? null
        : _painter(
            footer,
            const TextStyle(color: _muted, fontSize: 24),
            _contentWidth,
            align: TextAlign.center,
          );

    var imageHeight = 0.0;
    var imageDrawWidth = 0.0;
    if (image != null) {
      final scale = (_contentWidth / image.width).clamp(0.0, double.infinity);
      imageDrawWidth = image.width * scale;
      imageHeight = image.height * scale;
      if (imageHeight > _imageMaxHeight) {
        final shrink = _imageMaxHeight / imageHeight;
        imageHeight = _imageMaxHeight;
        imageDrawWidth *= shrink;
      }
    }

    var height = _pad;
    if (image != null) height += imageHeight + 32;
    if (titlePainter != null) height += titlePainter.height + 20;
    for (final row in laidOut) {
      height +=
          (row.label.height > row.value.height
              ? row.label.height
              : row.value.height) +
          rowPadV * 2;
    }
    if (footerPainter != null) height += footerPainter.height + 28;
    height += _pad;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, _width, height),
      Paint()..color = const Color(0xFFFFFFFF),
    );

    var y = _pad;
    if (image != null) {
      final backdrop = RRect.fromRectAndRadius(
        Rect.fromLTWH(_pad, y, _contentWidth, imageHeight),
        const Radius.circular(20),
      );
      canvas
        ..drawRRect(backdrop, Paint()..color = _imageBackdrop)
        ..save()
        ..clipRRect(backdrop);
      final dst = Rect.fromLTWH(
        _pad + (_contentWidth - imageDrawWidth) / 2,
        y,
        imageDrawWidth,
        imageHeight,
      );
      canvas
        ..drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          dst,
          Paint()..filterQuality = FilterQuality.high,
        )
        ..restore();
      y += imageHeight + 32;
    }
    if (titlePainter != null) {
      titlePainter.paint(canvas, Offset(_pad, y));
      y += titlePainter.height + 20;
    }

    final linePaint = Paint()
      ..color = _line
      ..strokeWidth = 2;
    canvas.drawLine(Offset(_pad, y), Offset(_width - _pad, y), linePaint);
    for (final row in laidOut) {
      final rowHeight = row.label.height > row.value.height
          ? row.label.height
          : row.value.height;
      row.label.paint(canvas, Offset(_pad, y + rowPadV));
      row.value.paint(
        canvas,
        Offset(_width - _pad - valueWidth, y + rowPadV),
      );
      y += rowHeight + rowPadV * 2;
      canvas.drawLine(Offset(_pad, y), Offset(_width - _pad, y), linePaint);
    }
    if (footerPainter != null) {
      footerPainter.paint(canvas, Offset(_pad, y + 28));
    }

    final picture = recorder.endRecording();
    final rendered = await picture.toImage(_width.round(), height.ceil());
    final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
    image?.dispose();
    rendered.dispose();
    return data!.buffer.asUint8List();
  }

  static TextPainter _painter(
    String text,
    TextStyle style,
    double maxWidth, {
    TextAlign align = TextAlign.left,
  }) {
    return TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: align,
    )..layout(
      minWidth: align == TextAlign.left ? 0 : maxWidth,
      maxWidth: maxWidth,
    );
  }
}
