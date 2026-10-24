import 'dart:async';
import 'dart:typed_data';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_service.dart';
import 'package:billing_baba/features/inventory/application/item_images_provider.dart';
import 'package:billing_baba/features/inventory/models/item_image_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_image_preview_dialog.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/pending_item_image.dart';
import 'package:billing_baba/shared/image/image_service.dart';
import 'package:billing_baba/shared/image/image_urls.dart';
import 'package:billing_baba/shared/media/image_display_context.dart';
import 'package:billing_baba/features/inventory/presentation/shared/item_image_pick_crop.dart';
import 'package:billing_baba/shared/media/pick_media_image.dart';
import 'package:billing_baba/shared/media/prepare_media_upload_bytes.dart';
import 'package:billing_baba/shared/widgets/app_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _maxGalleryImages = 20;
const _thumbSize = 52.0;

class ItemImageGallerySection extends ConsumerStatefulWidget {
  const ItemImageGallerySection({
    required this.itemId,
    this.label = '',
    this.seedPrimaryImageUrl,
    this.showEmptyAddAction = true,
    super.key,
  });

  final String itemId;
  final String label;
  final String? seedPrimaryImageUrl;
  final bool showEmptyAddAction;

  @override
  ConsumerState<ItemImageGallerySection> createState() =>
      _ItemImageGallerySectionState();
}

class _ItemImageGallerySectionState
    extends ConsumerState<ItemImageGallerySection> {
  final List<PendingItemImage> _pending = [];
  var _uploadGeneration = 0;
  var _seedApplied = false;
  final Set<String> _prefetchedImageIds = {};

  ItemImages get _imagesNotifier =>
      ref.read(itemImagesProvider(widget.itemId).notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _applySeedIfNeeded());
  }

  @override
  void didUpdateWidget(covariant ItemImageGallerySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seedPrimaryImageUrl != widget.seedPrimaryImageUrl ||
        oldWidget.itemId != widget.itemId) {
      _seedApplied = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _applySeedIfNeeded());
    }
  }

  void _applySeedIfNeeded() {
    if (_seedApplied) return;
    final seedUrl = widget.seedPrimaryImageUrl?.trim();
    if (seedUrl == null || seedUrl.isEmpty) return;

    _seedApplied = true;
    _imagesNotifier.seed([
      seedItemImageFromUrl(widget.itemId, seedUrl),
    ]);
    unawaited(_prefetchImageUrl(seedUrl));
  }

  Future<void> _invalidateGalleryImage(ItemImageModel image) async {
    await ref
        .read(imageServiceProvider)
        .invalidateImage(
          url: image.urlForGrid(),
          mediaAssetId: image.mediaAssetId,
          extraUrls: galleryImageUrls(image),
        );
  }

  Future<void> _prefetchGalleryImage(ItemImageModel image) async {
    try {
      final imageService = ref.read(imageServiceProvider);
      final thumbUrl = normalizeImageUrl(image.urlForGrid());
      final detailUrl = normalizeImageUrl(image.urlForDetail());
      final mediaAssetId = image.mediaAssetId?.trim();

      if (mediaAssetId != null && mediaAssetId.isNotEmpty) {
        await imageService.prefetchResolved(
          sourceMediaAssetId: mediaAssetId,
          context: ImageDisplayContext.galleryThumb,
          fallbackUrl: thumbUrl,
        );
        if (detailUrl != null) {
          await imageService.prefetchResolved(
            sourceMediaAssetId: mediaAssetId,
            context: ImageDisplayContext.detail,
            fallbackUrl: detailUrl,
          );
        }
        return;
      }

      if (thumbUrl != null) {
        await imageService.prefetchUrl(
          thumbUrl,
          cacheKey: buildImageCacheKey(fallbackUrl: thumbUrl),
        );
      }
    } on Object {
      // Best-effort thumbnail warm-up.
    }
  }

  Future<void> _prefetchImageUrl(String url) async {
    try {
      final normalized = normalizeImageUrl(url);
      if (normalized == null) return;
      await ref
          .read(imageServiceProvider)
          .prefetchUrl(
            normalized,
            cacheKey: buildImageCacheKey(fallbackUrl: normalized),
          );
    } on Object {
      // Best-effort thumbnail warm-up.
    }
  }

  void _syncPrimaryImageToInventoryList({String? primaryImageUrl}) {
    ref
        .read(inventoryItemsProvider.notifier)
        .patchItemPrimaryImageUrl(widget.itemId, primaryImageUrl);
  }

  Future<bool> _upload({
    String? replacesImageId,
    bool isPrimary = false,
  }) async {
    final remote = ref.read(itemImagesProvider(widget.itemId)).value ?? [];
    if (replacesImageId == null &&
        remote.length + _pending.length >= _maxGalleryImages) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Maximum $_maxGalleryImages images')),
        );
      }
      return false;
    }

    final picked = await pickMediaImageBytes(context: context);
    if (picked == null) return false;

    final cropOutcome = await cropItemImageBytes(
      context,
      imageBytes: picked.bytes,
    );
    final cropped = switch (cropOutcome) {
      ItemImageBytesCropUpdated(:final bytes) => bytes,
      _ => null,
    };
    if (cropped == null) return false;

    final generation = ++_uploadGeneration;
    final localId = 'local-$generation';
    final shouldBePrimary = isPrimary || remote.isEmpty;
    final pending = PendingItemImage(
      localId: localId,
      bytes: cropped,
      replacesImageId: replacesImageId,
      isPrimary: shouldBePrimary,
    );

    // Instant local preview — prepare + upload continue in the background.
    setState(() {
      _pending.removeWhere((p) => p.replacesImageId == replacesImageId);
      _pending.add(pending);
    });

    unawaited(
      _completeUpload(
        localId: localId,
        generation: generation,
        pickedBytes: cropped,
        pickedMime: 'image/jpeg',
        replacesImageId: replacesImageId,
        isPrimary: shouldBePrimary,
        remote: remote,
      ),
    );
    return true;
  }

  Future<void> _completeUpload({
    required String localId,
    required int generation,
    required Uint8List pickedBytes,
    required String pickedMime,
    required bool isPrimary,
    required List<ItemImageModel> remote,
    String? replacesImageId,
  }) async {
    try {
      final prepared = await prepareMediaUploadBytes(
        bytes: pickedBytes,
        mimeType: pickedMime,
      );

      if (!mounted || generation != _uploadGeneration) return;

      final service = await ref.read(inventoryServiceProvider.future);
      final uploaded = await service.uploadItemImage(
        widget.itemId,
        bytes: prepared.bytes,
        mimeType: prepared.mimeType,
        isPrimary: isPrimary,
        replacesImageId: replacesImageId,
      );

      if (replacesImageId != null) {
        final oldImage = remote
            .where((img) => img.id == replacesImageId)
            .firstOrNull;
        if (oldImage != null) {
          unawaited(_invalidateGalleryImage(oldImage));
        }
      }

      if (!mounted || generation != _uploadGeneration) return;

      _imagesNotifier.upsert(uploaded);
      setState(() {
        _pending.removeWhere((p) => p.localId == localId);
      });

      if (uploaded.isPrimary) {
        _syncPrimaryImageToInventoryList(
          primaryImageUrl: uploaded.urlForGrid(),
        );
      }

      unawaited(_prefetchGalleryImage(uploaded));
      unawaited(_imagesNotifier.refreshInBackground());
    } on Exception catch (error) {
      if (!mounted || generation != _uploadGeneration) return;
      setState(() {
        _pending.removeWhere((p) => p.localId == localId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Upload failed: $error')),
      );
    }
  }

  Future<bool> _confirmRemoveImage({required bool isPendingUpload}) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(isPendingUpload ? 'Discard image?' : 'Remove image?'),
            content: Text(
              isPendingUpload
                  ? 'This photo has not been saved to the item yet. '
                      'It will be discarded.'
                  : 'This image will be removed from the item gallery. '
                      'You can add it again later if needed.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(foregroundColor: AppColors.error),
                child: Text(isPendingUpload ? 'Discard' : 'Remove'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _discardPending(PendingItemImage pending) async {
    final confirmed = await _confirmRemoveImage(isPendingUpload: true);
    if (!confirmed) return;
    if (!mounted) return;
    setState(() {
      _uploadGeneration++;
      _pending.removeWhere((p) => p.localId == pending.localId);
    });
  }

  Future<bool> _deleteImage(ItemImageModel image) async {
    final confirmed = await _confirmRemoveImage(isPendingUpload: false);
    if (!confirmed) return false;

    final previous = ref.read(itemImagesProvider(widget.itemId)).value ?? [];
    _imagesNotifier.removeLocal(image.id);

    final remaining = previous
        .where((candidate) => candidate.id != image.id)
        .toList();
    final nextPrimary =
        remaining.where((candidate) => candidate.isPrimary).firstOrNull ??
        remaining.firstOrNull;
    _syncPrimaryImageToInventoryList(
      primaryImageUrl: nextPrimary?.urlForGrid(),
    );

    try {
      final service = await ref.read(inventoryServiceProvider.future);
      await service.deleteItemImage(widget.itemId, image.id);
      unawaited(_invalidateGalleryImage(image));
      unawaited(_imagesNotifier.refreshInBackground());
      return true;
    } on Exception catch (error) {
      _imagesNotifier.applyOptimistic(previous);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete failed: $error')),
        );
      }
      return false;
    }
  }

  Future<void> _setPrimary(ItemImageModel image) async {
    if (image.isPrimary) return;

    final previous = ref.read(itemImagesProvider(widget.itemId)).value ?? [];
    _imagesNotifier.setPrimaryLocal(image.id);
    _syncPrimaryImageToInventoryList(primaryImageUrl: image.urlForGrid());

    try {
      final service = await ref.read(inventoryServiceProvider.future);
      await service.setPrimaryItemImage(widget.itemId, image.id);
      unawaited(_imagesNotifier.refreshInBackground());
    } on Exception catch (error) {
      _imagesNotifier.applyOptimistic(previous);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not set primary: $error')),
      );
      rethrow;
    }
  }

  Future<void> _openPreview(
    List<ItemImageModel> images,
    int index,
  ) async {
    await showItemImagePreviewDialog(
      context: context,
      images: images,
      initialIndex: index,
      onSetPrimary: _setPrimary,
      onReplace: (image) => _upload(replacesImageId: image.id),
      onDelete: _deleteImage,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(itemImagesProvider(widget.itemId), (previous, next) {
      final images = next.value;
      if (images == null || images.isEmpty) return;
      for (final image in images) {
        if (_prefetchedImageIds.contains(image.id)) continue;
        _prefetchedImageIds.add(image.id);
        unawaited(_prefetchGalleryImage(image));
      }
    });

    final imagesAsync = ref.watch(itemImagesProvider(widget.itemId));
    final images = imagesAsync.value ?? const <ItemImageModel>[];
    final remote = List<ItemImageModel>.from(images)
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    final replacingIds = _pending
        .map((p) => p.replacesImageId)
        .whereType<String>()
        .toSet();
    final visibleRemote = remote
        .where((img) => !replacingIds.contains(img.id))
        .toList();
    final hasAny = visibleRemote.isNotEmpty || _pending.isNotEmpty;

    if (!hasAny) {
      if (!widget.showEmptyAddAction) {
        return const SizedBox.shrink();
      }

      if (imagesAsync.isLoading) {
        return Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: null,
            icon: const Icon(LucideIcons.imagePlus, size: 16),
            label: Text(
              widget.label.trim().isEmpty
                  ? 'Add Item Image'
                  : 'Add ${widget.label.replaceAll('Images', 'Image')}',
            ),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary.withValues(alpha: 0.55),
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        );
      }

      if (imagesAsync.hasError) {
        return Text(
          'Could not load images: ${imagesAsync.error}',
          style: const TextStyle(color: AppColors.error, fontSize: 12),
        );
      }

      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => _upload(isPrimary: true),
          icon: const Icon(LucideIcons.imagePlus, size: 16),
          label: Text(
            widget.label.trim().isEmpty
                ? 'Add Item Image'
                : 'Add ${widget.label.replaceAll('Images', 'Image')}',
          ),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primary,
            padding: EdgeInsets.zero,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label.trim().isNotEmpty) ...[
          Text(
            widget.label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (var i = 0; i < visibleRemote.length; i++)
              _RemoteThumb(
                image: visibleRemote[i],
                onTap: () => _openPreview(visibleRemote, i),
                onRemove: () => _deleteImage(visibleRemote[i]),
              ),
            for (final pending in _pending)
              _PendingThumb(
                bytes: pending.bytes,
                isPrimary: pending.isPrimary,
                onRemove: () => _discardPending(pending),
              ),
            if (remote.length + _pending.length < _maxGalleryImages)
              _AddChip(onTap: _upload),
          ],
        ),
      ],
    );
  }
}

class _RemoteThumb extends StatefulWidget {
  const _RemoteThumb({
    required this.image,
    required this.onTap,
    required this.onRemove,
  });

  final ItemImageModel image;
  final VoidCallback onTap;
  final Future<void> Function() onRemove;

  @override
  State<_RemoteThumb> createState() => _RemoteThumbState();
}

class _RemoteThumbState extends State<_RemoteThumb> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    return _GalleryThumbFrame(
      hovered: _hovered,
      isPrimary: widget.image.isPrimary,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      onTap: widget.onTap,
      onRemove: widget.onRemove,
      child: ClipRRect(
        borderRadius: AppRadius.smBorder,
        child: AppNetworkImage(
          imageUrl: widget.image.urlForGrid(),
          sourceMediaAssetId: widget.image.mediaAssetId,
          displayContext: ImageDisplayContext.galleryThumb,
          fit: BoxFit.contain,
          memCacheWidth: (_thumbSize * 2).round(),
          placeholder: ColoredBox(
            color: Colors.grey.shade100,
            child: const SizedBox.shrink(),
          ),
          errorWidget: ColoredBox(
            color: Colors.grey.shade100,
            child: const Icon(Icons.broken_image_outlined, size: 18),
          ),
        ),
      ),
    );
  }
}

class _PendingThumb extends StatefulWidget {
  const _PendingThumb({
    required this.bytes,
    required this.isPrimary,
    required this.onRemove,
  });

  final Uint8List bytes;
  final bool isPrimary;
  final Future<void> Function() onRemove;

  @override
  State<_PendingThumb> createState() => _PendingThumbState();
}

class _PendingThumbState extends State<_PendingThumb> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    return _GalleryThumbFrame(
      hovered: _hovered,
      isPrimary: widget.isPrimary,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      onRemove: widget.onRemove,
      child: Image.memory(
        widget.bytes,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.low,
        cacheWidth: (_thumbSize * MediaQuery.devicePixelRatioOf(context))
            .round(),
      ),
    );
  }
}

class _GalleryThumbFrame extends StatelessWidget {
  const _GalleryThumbFrame({
    required this.hovered,
    required this.isPrimary,
    required this.onHoverChanged,
    required this.onRemove,
    required this.child,
    this.onTap,
  });

  final bool hovered;
  final bool isPrimary;
  final ValueChanged<bool> onHoverChanged;
  final Future<void> Function() onRemove;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => onHoverChanged(true),
      onExit: (_) => onHoverChanged(false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.smBorder,
          child: Ink(
            width: _thumbSize,
            height: _thumbSize,
            decoration: BoxDecoration(
              borderRadius: AppRadius.smBorder,
              border: Border.all(color: const Color(0xFFE0E0E0)),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: AppRadius.smBorder,
                  child: child,
                ),
                if (isPrimary)
                  Positioned(
                    top: 2,
                    left: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: const Text(
                        'Primary',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: AnimatedOpacity(
                    opacity: hovered ? 1 : 0,
                    duration: const Duration(milliseconds: 120),
                    child: IgnorePointer(
                      ignoring: !hovered,
                      child: Material(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: const BorderRadius.only(
                          topRight: Radius.circular(6),
                          bottomLeft: Radius.circular(6),
                        ),
                        child: InkWell(
                          onTap: () => unawaited(onRemove()),
                          borderRadius: const BorderRadius.only(
                            topRight: Radius.circular(6),
                            bottomLeft: Radius.circular(6),
                          ),
                          child: const SizedBox(
                            width: 22,
                            height: 22,
                            child: Icon(
                              LucideIcons.x,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddChip extends StatelessWidget {
  const _AddChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.smBorder,
      child: Container(
        width: _thumbSize,
        height: _thumbSize,
        decoration: BoxDecoration(
          borderRadius: AppRadius.smBorder,
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.45)),
          color: AppColors.primary.withValues(alpha: 0.06),
        ),
        child: const Icon(LucideIcons.plus, size: 18, color: AppColors.primary),
      ),
    );
  }
}
