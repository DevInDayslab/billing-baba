import 'dart:typed_data';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_item_list_merge.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_image_gallery_section.dart';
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
    this.itemId,
    this.seedPrimaryImageUrl,
    super.key,
  });

  final ItemType itemType;
  final String? itemId;
  final String? seedPrimaryImageUrl;
  final List<Uint8List> pendingPhotos;
  final VoidCallback onAddPhotos;
  final ValueChanged<int> onPendingPhotoTap;

  bool get _isProduct => itemType == ItemType.product;

  String get _title => _isProduct ? 'Product Images' : 'Service Images';

  String get _addLabel => _isProduct ? 'Add product images' : 'Add service images';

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
          'Up to $_maxImages images. The first image is used as the primary photo.',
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
            seedPrimaryImageUrl: seedPrimaryImageUrl,
            showEmptyAddAction: true,
          )
        else
          _DraftImagesGallery(
            pendingPhotos: pendingPhotos,
            onAddPhotos: onAddPhotos,
            onPendingPhotoTap: onPendingPhotoTap,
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
    required this.addLabel,
    required this.maxImages,
  });

  final List<Uint8List> pendingPhotos;
  final VoidCallback onAddPhotos;
  final ValueChanged<int> onPendingPhotoTap;
  final String addLabel;
  final int maxImages;

  @override
  Widget build(BuildContext context) {
    if (pendingPhotos.isEmpty) {
      return _EmptyImagesDropZone(
        label: addLabel,
        onTap: onAddPhotos,
      );
    }

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < pendingPhotos.length; i++)
          _DraftThumb(
            bytes: pendingPhotos[i],
            isPrimary: i == 0,
            onTap: () => onPendingPhotoTap(i),
          ),
        if (pendingPhotos.length < maxImages)
          _AddImageChip(onTap: onAddPhotos),
      ],
    );
  }
}

class _EmptyImagesDropZone extends StatelessWidget {
  const _EmptyImagesDropZone({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Ink(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: saleFieldBorderColor),
            color: const Color(0xFFFAFAFA),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.imagePlus,
                size: 28,
                color: AppColors.primary.withValues(alpha: 0.9),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'JPG or PNG · tap to pick and crop',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DraftThumb extends StatelessWidget {
  const _DraftThumb({
    required this.bytes,
    required this.isPrimary,
    required this.onTap,
  });

  final Uint8List bytes;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
                child: Image.memory(
                  bytes,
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
