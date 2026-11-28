import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_item_list_merge.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/pending_gallery_media.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_image_gallery_section.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_images_empty_drop_zone.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/reorderable_item_gallery_strip.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/widgets/forms/form_field_label.dart';
import 'package:billing_baba/shared/widgets/forms/form_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _maxImages = 20;
const _thumbSize = 72.0;

/// Product images block for the Product Description tab (gallery + draft previews).
class AddItemProductImagesSection extends ConsumerWidget {
  const AddItemProductImagesSection({
    required this.itemType,
    required this.pendingPhotos,
    required this.onAddPhotos,
    required this.onPendingPhotoTap,
    required this.onReorderPendingPhoto,
    this.itemId,
    this.seedPrimaryImageUrl,
    super.key,
  });

  final ItemType itemType;
  final String? itemId;
  final String? seedPrimaryImageUrl;
  final List<PendingGalleryMedia> pendingPhotos;
  final VoidCallback onAddPhotos;
  final ValueChanged<int> onPendingPhotoTap;
  final void Function(int oldIndex, int newIndex) onReorderPendingPhoto;

  bool get _isProduct => itemType == ItemType.product;

  String get _title => _isProduct ? 'Product Images' : 'Service Images';

  String get _addLabel =>
      _isProduct ? 'Add product images' : 'Add service images';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final serverBacked =
        itemId != null && isServerBackedInventoryItemId(itemId!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormFieldLabel(label: _title),
        const SizedBox(height: FormSpacing.label),
        Text(
          'Up to $_maxImages files. Drag thumbnails to reorder — the first is the primary photo. Images and videos (MP4, WebM, MOV) are supported.',
          style: TextStyle(
            fontSize: 12,
            height: 1.35,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (serverBacked)
          ItemImageGallerySection(
            itemId: itemId!,
            label: '',
            emptyAddLabel: _addLabel,
            seedPrimaryImageUrl: seedPrimaryImageUrl,
            showEmptyAddAction: true,
          )
        else
          _DraftImagesGallery(
            pendingPhotos: pendingPhotos,
            onAddPhotos: onAddPhotos,
            onPendingPhotoTap: onPendingPhotoTap,
            onReorderPendingPhoto: onReorderPendingPhoto,
            addLabel: _addLabel,
            maxImages: _maxImages,
          ),
      ],
    );
  }
}

class _DraftImagesGallery extends StatelessWidget {
  const _DraftImagesGallery({
    required this.pendingPhotos,
    required this.onAddPhotos,
    required this.onPendingPhotoTap,
    required this.onReorderPendingPhoto,
    required this.addLabel,
    required this.maxImages,
  });

  final List<PendingGalleryMedia> pendingPhotos;
  final VoidCallback onAddPhotos;
  final ValueChanged<int> onPendingPhotoTap;
  final void Function(int oldIndex, int newIndex) onReorderPendingPhoto;
  final String addLabel;
  final int maxImages;

  @override
  Widget build(BuildContext context) {
    if (pendingPhotos.isEmpty) {
      return ItemImagesEmptyDropZone(
        label: addLabel,
        onTap: onAddPhotos,
      );
    }

    return ReorderableItemGalleryStrip(
      itemCount: pendingPhotos.length,
      onReorder: onReorderPendingPhoto,
      itemBuilder: (context, index, {required showPrimaryBadge}) => _DraftThumb(
        media: pendingPhotos[index],
        isPrimary: showPrimaryBadge,
        onTap: () => onPendingPhotoTap(index),
      ),
      trailing: pendingPhotos.length < maxImages
          ? _AddImageChip(onTap: onAddPhotos)
          : null,
    );
  }
}

class _DraftThumb extends StatelessWidget {
  const _DraftThumb({
    required this.media,
    required this.isPrimary,
    required this.onTap,
  });

  final PendingGalleryMedia media;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isVideo = media.isVideo;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.smBorder,
        child: Ink(
          width: _thumbSize,
          height: _thumbSize,
          decoration: BoxDecoration(
            borderRadius: AppRadius.smBorder,
            border: Border.all(color: saleFieldBorderColor),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: AppRadius.smBorder,
                child: isVideo
                    ? ColoredBox(
                        color: Colors.grey.shade200,
                        child: const Icon(
                          LucideIcons.video,
                          color: AppColors.primary,
                        ),
                      )
                    : Image.memory(
                        media.bytes,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        filterQuality: FilterQuality.low,
                      ),
              ),
              if (isPrimary)
                Positioned(
                  top: 4,
                  left: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'Primary',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddImageChip extends StatelessWidget {
  const _AddImageChip({required this.onTap});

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
        child: const Icon(LucideIcons.plus, size: 22, color: AppColors.primary),
      ),
    );
  }
}
