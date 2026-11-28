import 'dart:typed_data';

import 'package:billing_baba/features/inventory/presentation/shared/item_gallery_media_utils.dart';

/// Local gallery file before the item is saved or upload completes.
class PendingGalleryMedia {
  const PendingGalleryMedia({
    required this.bytes,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String mimeType;

  bool get isVideo => isItemGalleryVideoMime(mimeType);
}
