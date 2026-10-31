import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

/// Downscales large images before upload so PUT requests stay small/fast.
///
/// Rack/item photos are normalized to JPEG when re-encoded. Keeps original bytes
/// when already small, or when encoding would grow size.
Future<({Uint8List bytes, String mimeType})> prepareMediaUploadBytes({
  required Uint8List bytes,
  required String mimeType,
  int maxSide = 1280,
  int skipBelowBytes = 350 * 1024,
  int jpegQuality = 88,
  int? maxBytes,
}) async {
  final preferJpeg =
      mimeType.toLowerCase().contains('jpeg') ||
      mimeType.toLowerCase().contains('jpg');

  if (bytes.lengthInBytes <= skipBelowBytes && !preferJpeg) {
    return _enforceMaxBytes(
      bytes: bytes,
      mimeType: mimeType,
      maxBytes: maxBytes,
    );
  }

  try {
    final probe = await ui.instantiateImageCodec(bytes);
    final probeFrame = await probe.getNextFrame();
    final original = probeFrame.image;
    final width = original.width;
    final height = original.height;
    original.dispose();

    final needsResize = width > maxSide || height > maxSide;
    if (!needsResize && bytes.lengthInBytes <= skipBelowBytes) {
      if (preferJpeg && mimeType != 'image/jpeg') {
        final decoded = img.decodeImage(bytes);
        if (decoded != null) {
          final jpg = Uint8List.fromList(
            img.encodeJpg(decoded, quality: jpegQuality),
          );
          if (jpg.lengthInBytes <= bytes.lengthInBytes) {
            return _enforceMaxBytes(
              bytes: jpg,
              mimeType: 'image/jpeg',
              maxBytes: maxBytes,
              decoded: decoded,
              jpegQuality: jpegQuality,
            );
          }
        }
      }
      return _enforceMaxBytes(
        bytes: bytes,
        mimeType: preferJpeg ? 'image/jpeg' : mimeType,
        maxBytes: maxBytes,
      );
    }

    final targetWidth = width >= height ? maxSide : null;
    final targetHeight = height > width ? maxSide : null;
    final scaled = await ui.instantiateImageCodec(
      bytes,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );
    final frame = await scaled.getNextFrame();
    final image = frame.image;
    final pngEncoded = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();

    if (pngEncoded == null) {
      return _enforceMaxBytes(
        bytes: bytes,
        mimeType: mimeType,
        maxBytes: maxBytes,
      );
    }

    final pngBytes = pngEncoded.buffer.asUint8List();
    final decoded = img.decodeImage(pngBytes);
    if (decoded == null) {
      return _enforceMaxBytes(
        bytes: bytes,
        mimeType: mimeType,
        maxBytes: maxBytes,
      );
    }

    if (preferJpeg) {
      final jpg = Uint8List.fromList(
        img.encodeJpg(decoded, quality: jpegQuality),
      );
      if (jpg.lengthInBytes >= bytes.lengthInBytes &&
          bytes.lengthInBytes <= skipBelowBytes) {
        return _enforceMaxBytes(
          bytes: bytes,
          mimeType: 'image/jpeg',
          maxBytes: maxBytes,
          decoded: decoded,
          jpegQuality: jpegQuality,
        );
      }
      return _enforceMaxBytes(
        bytes: jpg,
        mimeType: 'image/jpeg',
        maxBytes: maxBytes,
        decoded: decoded,
        jpegQuality: jpegQuality,
      );
    }

    if (pngBytes.lengthInBytes >= bytes.lengthInBytes) {
      return _enforceMaxBytes(
        bytes: bytes,
        mimeType: mimeType,
        maxBytes: maxBytes,
        decoded: decoded,
        jpegQuality: jpegQuality,
      );
    }
    return _enforceMaxBytes(
      bytes: pngBytes,
      mimeType: 'image/png',
      maxBytes: maxBytes,
      decoded: decoded,
      jpegQuality: jpegQuality,
    );
  } on Object {
    final fallbackMime = preferJpeg ? 'image/jpeg' : mimeType;
    return _enforceMaxBytes(
      bytes: bytes,
      mimeType: fallbackMime,
      maxBytes: maxBytes,
    );
  }
}

({Uint8List bytes, String mimeType}) _enforceMaxBytes({
  required Uint8List bytes,
  required String mimeType,
  int? maxBytes,
  img.Image? decoded,
  int jpegQuality = 88,
}) {
  if (maxBytes == null || bytes.lengthInBytes <= maxBytes) {
    return (bytes: bytes, mimeType: mimeType);
  }

  img.Image? image = decoded ?? img.decodeImage(bytes);
  if (image == null) {
    return (bytes: bytes, mimeType: mimeType);
  }

  var quality = jpegQuality;
  while (quality >= 40) {
    final jpg = Uint8List.fromList(img.encodeJpg(image, quality: quality));
    if (jpg.lengthInBytes <= maxBytes) {
      return (bytes: jpg, mimeType: 'image/jpeg');
    }
    quality -= 12;
  }

  var width = image.width;
  var height = image.height;
  while (width > 480 && height > 480) {
    width = (width * 0.85).round();
    height = (height * 0.85).round();
    final resized = img.copyResize(image, width: width, height: height);
    final jpg = Uint8List.fromList(img.encodeJpg(resized, quality: 72));
    if (jpg.lengthInBytes <= maxBytes) {
      return (bytes: jpg, mimeType: 'image/jpeg');
    }
  }

  return (bytes: bytes, mimeType: mimeType);
}
