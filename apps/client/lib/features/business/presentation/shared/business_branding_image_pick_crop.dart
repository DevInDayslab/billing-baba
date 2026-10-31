import 'dart:typed_data';

import 'package:billing_baba/features/inventory/presentation/shared/item_image_pick_crop.dart';
import 'package:billing_baba/shared/media/pick_media_image.dart';
import 'package:billing_baba/shared/media/prepare_media_upload_bytes.dart';
import 'package:flutter/material.dart';

typedef BusinessBrandingImagePickResult = ({
  Uint8List bytes,
  String mimeType,
  Uint8List previewBytes,
});

String preferredBusinessBrandingOutputMime(Set<String> allowedMimes) {
  if (allowedMimes.length == 1 && allowedMimes.contains('image/png')) {
    return 'image/png';
  }
  if (allowedMimes.contains('image/jpeg')) return 'image/jpeg';
  return allowedMimes.first;
}

/// Pick from disk/gallery, crop (same editor as item photos), then prepare for upload.
Future<BusinessBrandingImagePickResult?> pickAndPrepareBusinessBrandingImage({
  required BuildContext context,
  Set<String> allowedMimes = kDefaultMediaImageMimes,
  int maxBytes = kDefaultMediaImageMaxBytes,
}) async {
  final picked = await pickMediaImageBytes(
    context: context,
    allowedMimes: allowedMimes,
    maxBytes: maxBytes,
  );
  if (picked == null || !context.mounted) return null;

  return recropBusinessBrandingImage(
    context: context,
    sourceBytes: picked.bytes,
    maxBytes: maxBytes,
    allowedOutputMimes: allowedMimes,
  );
}

/// Re-open the crop editor for bytes already in memory (create flow or local preview).
Future<BusinessBrandingImagePickResult?> recropBusinessBrandingImage({
  required BuildContext context,
  required Uint8List sourceBytes,
  int maxBytes = kDefaultMediaImageMaxBytes,
  Set<String> allowedOutputMimes = kDefaultMediaImageMimes,
}) async {
  final cropOutcome = await cropItemImageBytes(
    context,
    imageBytes: sourceBytes,
  );
  if (!context.mounted || cropOutcome == null) return null;

  final croppedBytes = switch (cropOutcome) {
    ItemImageBytesCropRemoved() => null,
    ItemImageBytesCropUpdated(:final bytes) => bytes,
  };
  if (croppedBytes == null) return null;

  final outputMime = preferredBusinessBrandingOutputMime(allowedOutputMimes);
  final prepared = await prepareMediaUploadBytes(
    bytes: croppedBytes,
    mimeType: outputMime,
    maxBytes: maxBytes,
  );

  if (!allowedOutputMimes.contains(prepared.mimeType) &&
      allowedOutputMimes.contains('image/png')) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not keep PNG under size limit. Try a smaller crop.',
          ),
        ),
      );
    }
    return null;
  }

  return (
    bytes: prepared.bytes,
    mimeType: prepared.mimeType,
    previewBytes: croppedBytes,
  );
}
