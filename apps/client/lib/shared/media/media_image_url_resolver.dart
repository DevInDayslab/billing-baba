import 'package:billing_baba/shared/media/image_display_context.dart';
import 'package:billing_baba/shared/media/image_variant.dart';
import 'package:billing_baba/shared/media/media_image_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MediaImageUrlResolver {
  MediaImageUrlResolver(this._ref);

  final Ref _ref;

  Future<String> resolve({
    required String sourceMediaAssetId,
    required ImageDisplayContext context,
    String? fallbackUrl,
  }) async {
    final preferred = context.preferredVariant;
    final chain = _fallbackChain(preferred);

    // Staging rack/item uploads often have no variants — resolve source first
    // to avoid three variant 404s per thumbnail.
    if (preferred == ImageVariant.thumbnail &&
        _isStagingObjectUrl(fallbackUrl)) {
      final sourceUrl = await _readSourceUrl(sourceMediaAssetId);
      if (sourceUrl != null && sourceUrl.isNotEmpty) return sourceUrl;
    }

    // Resolve preferred variant and source in parallel — avoids 2–4 sequential
    // API round-trips per thumbnail (common on list/rack/profile warm-up).
    final parallel = await Future.wait<String?>([
      _readVariantUrl(sourceMediaAssetId, preferred),
      _readSourceUrl(sourceMediaAssetId),
    ]);
    for (final url in parallel) {
      if (url != null && url.isNotEmpty) return url;
    }

    for (final variant in chain) {
      if (variant == preferred) continue;
      final url = await _readVariantUrl(sourceMediaAssetId, variant);
      if (url != null && url.isNotEmpty) return url;
    }

    if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
      return fallbackUrl;
    }

    throw StateError('Unable to resolve image URL for $sourceMediaAssetId');
  }

  Future<String?> _readVariantUrl(
    String sourceMediaAssetId,
    ImageVariant variant,
  ) async {
    try {
      final url = await _ref.read(
        mediaVariantUrlProvider((
          sourceMediaAssetId: sourceMediaAssetId,
          variant: variant,
        )).future,
      );
      if (url.isEmpty) return null;
      return url;
    } on Object {
      return null;
    }
  }

  Future<String?> _readSourceUrl(String sourceMediaAssetId) async {
    try {
      final sourceUrl = await _ref.read(
        mediaSourceUrlProvider(sourceMediaAssetId).future,
      );
      if (sourceUrl.isEmpty) return null;
      return sourceUrl;
    } on Object {
      return null;
    }
  }

  Future<String> resolveSource({
    required String sourceMediaAssetId,
    String? fallbackUrl,
  }) async {
    final sourceUrl = await _readSourceUrl(sourceMediaAssetId);
    if (sourceUrl != null && sourceUrl.isNotEmpty) return sourceUrl;

    if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
      return fallbackUrl;
    }

    throw StateError('Unable to resolve source URL for $sourceMediaAssetId');
  }

  bool _isStagingObjectUrl(String? url) {
    final normalized = url?.trim();
    if (normalized == null || normalized.isEmpty) return false;
    return normalized.contains('/staging/');
  }

  List<ImageVariant> _fallbackChain(ImageVariant preferred) {
    switch (preferred) {
      case ImageVariant.thumbnail:
        return [
          ImageVariant.thumbnail,
          ImageVariant.medium,
          ImageVariant.original,
        ];
      case ImageVariant.medium:
        return [
          ImageVariant.medium,
          ImageVariant.original,
          ImageVariant.thumbnail,
        ];
      case ImageVariant.original:
        return [
          ImageVariant.original,
          ImageVariant.medium,
          ImageVariant.thumbnail,
        ];
    }
  }
}

final mediaImageUrlResolverProvider = Provider<MediaImageUrlResolver>(
  MediaImageUrlResolver.new,
);
