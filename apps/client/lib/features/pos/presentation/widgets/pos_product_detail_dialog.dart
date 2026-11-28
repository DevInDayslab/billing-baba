import 'dart:async';
import 'dart:ui' as ui;

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_providers.dart';
import 'package:billing_baba/features/inventory/application/item_images_provider.dart';
import 'package:billing_baba/features/inventory/models/item_image_model.dart';
import 'package:billing_baba/features/inventory/models/item_location_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_detail_header.dart';
import 'package:billing_baba/features/pos/application/pos_cart_provider.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/pos_item_thumbnail.dart';
import 'package:billing_baba/features/pos/presentation/widgets/pos_stock_limit_dialog.dart';
import 'package:billing_baba/shared/media/image_display_context.dart';
import 'package:billing_baba/shared/utils/platform_file_output.dart';
import 'package:billing_baba/shared/widgets/app_network_image.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

final _currency = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

/// E-commerce-style product quick view for POS / sale screen catalogs.
Future<void> showPosProductDetailDialog(
  BuildContext context, {
  required WidgetRef ref,
  required PosItem item,
  String cartSessionKey = defaultPosCartSessionKey,
  VoidCallback? onAddedToCart,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => PosProductDetailDialog(
      item: item,
      cartSessionKey: cartSessionKey,
      onAddedToCart: onAddedToCart,
    ),
  );
}

class PosProductDetailDialog extends ConsumerStatefulWidget {
  const PosProductDetailDialog({
    required this.item,
    required this.cartSessionKey,
    this.onAddedToCart,
    super.key,
  });

  final PosItem item;
  final String cartSessionKey;
  final VoidCallback? onAddedToCart;

  @override
  ConsumerState<PosProductDetailDialog> createState() =>
      _PosProductDetailDialogState();
}

class _PosProductDetailDialogState
    extends ConsumerState<PosProductDetailDialog> {
  final _shareCaptureKey = GlobalKey();

  var _selectedImageIndex = 0;
  var _quantity = 1;
  var _seedApplied = false;
  var _sharing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _seedGalleryIfNeeded());
  }

  void _seedGalleryIfNeeded() {
    if (_seedApplied) return;
    final seedUrl = widget.item.imageUrl?.trim();
    if (seedUrl == null || seedUrl.isEmpty) return;
    _seedApplied = true;
    ref.read(itemImagesProvider(widget.item.id).notifier).seed([
      seedItemImageFromUrl(widget.item.id, seedUrl),
    ]);
  }

  Future<void> _addToCart() async {
    final notifier = ref.read(
      posCartProvider(sessionKey: widget.cartSessionKey).notifier,
    );
    final live = notifier.resolveLiveItem(widget.item);
    final current = notifier.cartQuantityFor(live.id);
    final target = current + _quantity;

    if (current == 0) {
      await tryAddPosCartItem(
        context: context,
        ref: ref,
        sessionKey: widget.cartSessionKey,
        item: live,
      );
      if (!mounted) return;
      final afterFirst = notifier.cartQuantityFor(live.id);
      if (afterFirst > 0 && target > afterFirst) {
        await tryApplyPosCartQuantity(
          context: context,
          ref: ref,
          sessionKey: widget.cartSessionKey,
          itemId: live.id,
          targetQty: target,
        );
      }
    } else {
      await tryApplyPosCartQuantity(
        context: context,
        ref: ref,
        sessionKey: widget.cartSessionKey,
        itemId: live.id,
        targetQty: target,
      );
    }

    if (!mounted) return;
    widget.onAddedToCart?.call();
    Navigator.of(context).pop();
  }

  Future<void> _shareProductDetails(String productName) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final boundary =
          _shareCaptureKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) return;

      final pixelRatio = MediaQuery.devicePixelRatioOf(context);

      if (boundary.debugNeedsPaint) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      if (!mounted) return;

      final image = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final stem = productName
          .trim()
          .replaceAll(RegExp(r'[^\w\s-]+'), '')
          .replaceAll(RegExp(r'\s+'), '_');
      final filename = stem.isEmpty
          ? 'product_details.png'
          : '${stem}_details.png';

      await PlatformFileOutput.shareFromTemp(
        filename: filename,
        bytes: byteData.buffer.asUint8List(),
        mimeType: 'image/png',
        extension: 'png',
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(posCartProvider(sessionKey: widget.cartSessionKey));
    final liveItem = ref
        .read(posCartProvider(sessionKey: widget.cartSessionKey).notifier)
        .resolveLiveItem(widget.item);
    final detailAsync = ref.watch(productDetailProvider(widget.item.id));
    final contextData = ref.watch(productDetailContextProvider(widget.item.id));
    final locations =
        ref.watch(itemLocationsProvider(widget.item.id)).value ?? const [];
    final imagesAsync = ref.watch(itemImagesProvider(widget.item.id));

    final inventoryItem = detailAsync.value;
    final displayName = inventoryItem?.name ?? liveItem.name;
    final description = inventoryItem?.description?.trim();
    final hsn = (inventoryItem?.hsnCode ?? liveItem.hsnCode)?.trim();
    final barcode = (inventoryItem?.barcode ?? liveItem.sku).trim();
    final unit = inventoryItem?.baseUnitShortName ?? liveItem.unit;
    final mrp = inventoryItem?.mrp ?? liveItem.mrp;
    final selling = inventoryItem?.salePrice ?? liveItem.price;
    final categoryName = contextData.categoryName ?? liveItem.categoryName;
    final brandName = contextData.brandName ?? liveItem.brandName?.trim();
    final inStock = !liveItem.isOutOfStock;
    final maxDialogHeight = MediaQuery.sizeOf(context).height * 0.9;
    final useSideBySide = MediaQuery.sizeOf(context).width >= 720;

    final images = imagesAsync.value ?? const <ItemImageModel>[];
    final galleryImages = images.isNotEmpty
        ? images.sorted((a, b) => a.sortOrder.compareTo(b.sortOrder))
        : const <ItemImageModel>[];
    final safeImageIndex = galleryImages.isEmpty
        ? 0
        : _selectedImageIndex.clamp(0, galleryImages.length - 1);

    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.lg,
      ),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
      child: RepaintBoundary(
        key: _shareCaptureKey,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 920,
            maxHeight: maxDialogHeight,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Product details',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Share',
                      onPressed: _sharing
                          ? null
                          : () => unawaited(_shareProductDetails(displayName)),
                      icon: _sharing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(LucideIcons.share2, size: 20),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _sharing
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(LucideIcons.x, size: 20),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: useSideBySide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _GallerySection(
                                item: liveItem,
                                images: galleryImages,
                                selectedIndex: safeImageIndex,
                                onSelectIndex: (index) {
                                  setState(() => _selectedImageIndex = index);
                                },
                              ),
                            ),
                            const SizedBox(width: AppSpacing.lg),
                            Expanded(
                              child: _DetailsSection(
                                name: displayName,
                                brandName: brandName,
                                categoryName: categoryName,
                                inStock: inStock,
                                stock: liveItem.stock,
                                unit: unit,
                                selling: selling,
                                mrp: mrp,
                                barcode: barcode,
                                hsn: hsn,
                                description: description,
                                locations: locations,
                                detailLoading: detailAsync.isLoading,
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _GallerySection(
                              item: liveItem,
                              images: galleryImages,
                              selectedIndex: safeImageIndex,
                              onSelectIndex: (index) {
                                setState(() => _selectedImageIndex = index);
                              },
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            _DetailsSection(
                              name: displayName,
                              brandName: brandName,
                              categoryName: categoryName,
                              inStock: inStock,
                              stock: liveItem.stock,
                              unit: unit,
                              selling: selling,
                              mrp: mrp,
                              barcode: barcode,
                              hsn: hsn,
                              description: description,
                              locations: locations,
                              detailLoading: detailAsync.isLoading,
                            ),
                          ],
                        ),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  children: [
                    _QuantityStepper(
                      quantity: _quantity,
                      enabled: inStock,
                      max: liveItem.stock > 0 ? liveItem.stock : null,
                      onChanged: (value) => setState(() => _quantity = value),
                    ),
                    const SizedBox(width: AppSpacing.lg),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: inStock
                            ? () => unawaited(_addToCart())
                            : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(LucideIcons.shoppingCart, size: 18),
                        label: Text(inStock ? 'Add to bill' : 'Out of stock'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GallerySection extends StatelessWidget {
  const _GallerySection({
    required this.item,
    required this.images,
    required this.selectedIndex,
    required this.onSelectIndex,
  });

  final PosItem item;
  final List<ItemImageModel> images;
  final int selectedIndex;
  final ValueChanged<int> onSelectIndex;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);

    Widget mainImage;
    if (images.isNotEmpty) {
      final image = images[selectedIndex.clamp(0, images.length - 1)];
      mainImage = AppNetworkImage(
        imageUrl: image.urlForDetail(),
        sourceMediaAssetId: image.mediaAssetId,
        displayContext: ImageDisplayContext.detail,
        fit: BoxFit.contain,
        memCacheWidth: (360 * dpr).round(),
        loadWhenVisible: false,
        placeholder: PosItemThumbnail(item: item),
        errorWidget: PosItemThumbnail(item: item),
      );
    } else {
      mainImage = PosItemThumbnail(item: item);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.iconBackground,
              borderRadius: AppRadius.mdBorder,
              border: Border.all(color: const Color(0xFFE8E8E8)),
            ),
            child: ClipRRect(
              borderRadius: AppRadius.mdBorder,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: mainImage,
              ),
            ),
          ),
        ),
        if (images.length > 1) ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, index) {
                final image = images[index];
                final selected = index == selectedIndex;
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onSelectIndex(index),
                    borderRadius: AppRadius.smBorder,
                    child: Ink(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        borderRadius: AppRadius.smBorder,
                        border: Border.all(
                          color: selected
                              ? AppColors.primary
                              : const Color(0xFFE0E0E0),
                          width: selected ? 2 : 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: AppRadius.smBorder,
                        child: AppNetworkImage(
                          imageUrl: image.urlForGrid(),
                          sourceMediaAssetId: image.mediaAssetId,
                          displayContext: ImageDisplayContext.grid,
                          fit: BoxFit.cover,
                          memCacheWidth: (64 * dpr).round(),
                          loadWhenVisible: false,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _DetailsSection extends StatelessWidget {
  const _DetailsSection({
    required this.name,
    required this.brandName,
    required this.categoryName,
    required this.inStock,
    required this.stock,
    required this.unit,
    required this.selling,
    required this.mrp,
    required this.barcode,
    required this.hsn,
    required this.description,
    required this.locations,
    required this.detailLoading,
  });

  final String name;
  final String? brandName;
  final String categoryName;
  final bool inStock;
  final int stock;
  final String unit;
  final double selling;
  final double? mrp;
  final String barcode;
  final String? hsn;
  final String? description;
  final List<ItemLocationModel> locations;
  final bool detailLoading;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasMrp = mrp != null && mrp! > 0;
    final meta = <_MetaRow>[];

    if (barcode.isNotEmpty) {
      meta.add(_MetaRow('Barcode', barcode));
    }
    if (hsn != null && hsn!.isNotEmpty) {
      meta.add(_MetaRow('HSN', hsn!));
    }
    if (categoryName.trim().isNotEmpty &&
        categoryName.toLowerCase() != 'uncategorized') {
      meta.add(_MetaRow('Category', categoryName));
    }
    for (final line in _storageLines(locations)) {
      meta.add(_MetaRow(line.label, line.value));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          name,
          style: textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        if (brandName != null && brandName!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            brandName!,
            style: textTheme.titleSmall?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        _StockBadge(inStock: inStock),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Qty left: $stock $unit',
          style: textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (hasMrp) ...[
              Text(
                _currency.format(mrp),
                style: textTheme.titleSmall?.copyWith(
                  color: AppColors.textSecondary,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
            Text(
              _currency.format(selling),
              style: textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
        if (detailLoading) ...[
          const SizedBox(height: AppSpacing.md),
          const LinearProgressIndicator(minHeight: 2),
        ],
        if (description != null && description!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Description',
            style: textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            description!,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
              height: 1.45,
            ),
          ),
        ],
        if (meta.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Details',
            style: textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final row in meta)
            InventoryDetailMetaLine(
              label: row.label,
              value: row.value,
              valueColor: row.valueColor,
            ),
        ],
      ],
    );
  }
}

class _MetaRow {
  const _MetaRow(this.label, this.value, {this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;
}

class _StockBadge extends StatelessWidget {
  const _StockBadge({required this.inStock});

  final bool inStock;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: inStock ? AppColors.successSoft : AppColors.dangerSoft,
          borderRadius: AppRadius.smBorder,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xxs,
          ),
          child: Text(
            inStock ? 'In stock' : 'Out of stock',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: inStock ? AppColors.success : AppColors.danger,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({
    required this.quantity,
    required this.enabled,
    required this.onChanged,
    this.max,
  });

  final int quantity;
  final bool enabled;
  final int? max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final canIncrease = enabled && (max == null || quantity < max!);

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFE0E0E0)),
        borderRadius: AppRadius.mdBorder,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepperIconButton(
            icon: LucideIcons.minus,
            enabled: enabled && quantity > 1,
            onPressed: () => onChanged(quantity - 1),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              '$quantity',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
          ),
          _StepperIconButton(
            icon: LucideIcons.plus,
            enabled: canIncrease,
            onPressed: () => onChanged(quantity + 1),
          ),
        ],
      ),
    );
  }
}

class _StepperIconButton extends StatelessWidget {
  const _StepperIconButton({
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: enabled ? onPressed : null,
      icon: Icon(icon, size: 18),
      color: AppColors.primary,
      splashRadius: 20,
    );
  }
}

List<_MetaRow> _storageLines(List<ItemLocationModel> locations) {
  final lines = <_MetaRow>[];
  for (final location in locations) {
    final rack = location.rack?.trim();
    if (rack != null && rack.isNotEmpty) {
      lines.add(_MetaRow('Rack', rack));
    }
    final shelf = location.shelf?.trim();
    if (shelf != null && shelf.isNotEmpty) {
      lines.add(_MetaRow('Shelf', shelf));
    }
    if (lines.isNotEmpty) break;
  }
  return lines;
}
