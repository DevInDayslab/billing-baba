import 'dart:typed_data';

import 'package:billing_baba/features/inventory/presentation/shared/item_gallery_media_utils.dart';
import 'package:billing_baba/shared/media/pick_media_image.dart';
import 'package:flutter/material.dart';

const Set<String> kItemGalleryVideoMimes = {
  'video/mp4',
  'video/webm',
  'video/quicktime',
};

const int kItemGalleryVideoMaxBytes = 10 * 1024 * 1024;

Set<String> get kItemGalleryPickMimes => {
  ...kDefaultMediaImageMimes,
  ...kItemGalleryVideoMimes,
};

/// Picks one gallery file (image or video). Images stay within [kDefaultMediaImageMaxBytes].
Future<({Uint8List bytes, String mimeType})?> pickItemGalleryMediaBytes({
  required BuildContext context,
}) async {
  final picked = await pickMediaImageBytes(
    context: context,
    allowedMimes: kItemGalleryPickMimes,
    maxBytes: kItemGalleryVideoMaxBytes,
  );
  if (picked == null) return null;

  if (isItemGalleryVideoMime(picked.mimeType)) {
    return picked;
  }

  if (picked.bytes.length > kDefaultMediaImageMaxBytes) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Image is too large (max ${(kDefaultMediaImageMaxBytes / (1024 * 1024)).toStringAsFixed(0)} MB)',
          ),
        ),
      );
    }
    return null;
  }

  return picked;
}
