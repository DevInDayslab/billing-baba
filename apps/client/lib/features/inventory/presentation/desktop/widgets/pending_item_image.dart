
import 'package:flutter/foundation.dart';

/// Local optimistic thumbnail while an item-image upload is in flight.
class PendingItemImage {
  PendingItemImage({
    required this.localId,
    required this.bytes,
    required this.mimeType,
    this.replacesImageId,
    this.isPrimary = false,
  });

  final String localId;
  final Uint8List bytes;
  final String mimeType;
  final String? replacesImageId;
  final bool isPrimary;

  /// Upload progress from 0 to 1 (preparing counts as 0).
  final ValueNotifier<double> progress = ValueNotifier<double>(0);
}
