import 'dart:typed_data';

import 'package:billing_baba/features/inventory/application/inventory_stock_calculator.dart';
import 'package:billing_baba/features/inventory/application/item_images_provider.dart';
import 'package:billing_baba/features/inventory/models/item_image_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_detail_header.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_stock_utils.dart';
import 'package:billing_baba/shared/image/image_service.dart';
import 'package:billing_baba/shared/image/image_urls.dart';
import 'package:billing_baba/shared/media/image_display_context.dart';
import 'package:billing_baba/shared/utils/output_error_mapper.dart';
import 'package:billing_baba/shared/utils/platform_file_output.dart';
import 'package:billing_baba/shared/utils/whatsapp_launcher.dart';
import 'package:billing_baba/shared/widgets/share_menu_button.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

final _currency = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

/// Builds share text and dispatches to Email / WhatsApp / SMS with item image.
class InventoryItemShareHandler {
  static String buildMessage({
    required InventoryItem item,
    required InventoryDetailHeaderMode mode,
    ItemStockMetrics? stockMetrics,
    String? categoryName,
  }) {
    final metrics =
        stockMetrics ?? InventoryStockCalculator.metricsFromItem(item);
    final lines = <String>[
      'Item details',
      '',
      'Name: ${item.name.trim()}',
      'Sale Price: ${_formatMoney(item.salePrice)}${item.salePriceTaxSuffix}',
      'Purchase Price: ${_formatMoney(item.purchasePrice)}${item.purchasePriceTaxSuffix}',
    ];

    if (mode == InventoryDetailHeaderMode.product) {
      lines.add(
        'Stock Quantity: ${formatQuantityValue(metrics.physicalQuantity)}',
      );
      if (item.baseUnitShortName?.trim().isNotEmpty ?? false) {
        lines.add('Unit: ${item.baseUnitShortName!.trim()}');
      }
    } else {
      lines.add(
        'Category: ${displayOrDash(categoryName)}',
      );
      lines.add(
        'Unit: ${displayOrDash(item.baseUnitShortName)}',
      );
    }

    if (item.barcode?.trim().isNotEmpty ?? false) {
      lines.add('Barcode: ${item.barcode!.trim()}');
    }
    if (item.description?.trim().isNotEmpty ?? false) {
      lines.add('');
      lines.add(item.description!.trim());
    }

    return lines.join('\n');
  }

  static Future<void> share({
    required BuildContext context,
    required WidgetRef ref,
    required ShareChannel channel,
    required InventoryItem item,
    required InventoryDetailHeaderMode mode,
    ItemStockMetrics? stockMetrics,
    String? categoryName,
  }) async {
    try {
      final message = buildMessage(
        item: item,
        mode: mode,
        stockMetrics: stockMetrics,
        categoryName: categoryName,
      );
      final images = await _loadItemImages(ref, item.id);
      final imageBytes = await _loadShareImageBytes(
        ref,
        item: item,
        images: images,
      );

      if (!context.mounted) return;

      switch (channel) {
        case ShareChannel.whatsApp:
          await _shareWhatsApp(context, message, imageBytes, item.name);
        case ShareChannel.email:
          await _shareEmail(context, message, imageBytes, item.name);
        case ShareChannel.sms:
          await _shareSms(context, message, imageBytes, item.name);
      }
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(OutputErrorMapper.exportMessage(error))),
      );
    }
  }

  static Future<void> _shareWhatsApp(
    BuildContext context,
    String message,
    Uint8List? imageBytes,
    String itemName,
  ) async {
    if (imageBytes == null) {
      final opened = await WhatsAppLauncher.openChat(message: message);
      if (!context.mounted) return;
      if (!opened) {
        await _shareTextOnly(message);
        if (!context.mounted) return;
        _showChannelFallbackSnackBar(context, 'WhatsApp');
      }
      return;
    }

    if (PlatformFileOutput.isMobile) {
      await _shareWithImage(message, imageBytes, itemName);
      return;
    }

    final opened = await WhatsAppLauncher.openChat(message: message);
    try {
      await _shareWithImage(message, imageBytes, itemName);
    } on Object {
      // Share sheet may be unavailable; chat may still be open.
    }
    if (!context.mounted) return;
    if (!opened) {
      _showChannelFallbackSnackBar(context, 'WhatsApp');
    }
  }

  static Future<void> _shareEmail(
    BuildContext context,
    String message,
    Uint8List? imageBytes,
    String itemName,
  ) async {
    final subject = Uri.encodeComponent('Item: ${itemName.trim()}');
    final body = Uri.encodeComponent(message);
    final uri = Uri.parse('mailto:?subject=$subject&body=$body');

    if (imageBytes != null) {
      if (PlatformFileOutput.isMobile) {
        await _shareWithImage(message, imageBytes, itemName);
        return;
      }

      final opened =
          await canLaunchUrl(uri) &&
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      try {
        await _shareWithImage(message, imageBytes, itemName);
      } on Object {
        // Share sheet may be unavailable; mail client may still be open.
      }
      if (!context.mounted) return;
      if (!opened) {
        _showChannelFallbackSnackBar(context, 'Email');
      }
      return;
    }

    final opened =
        await canLaunchUrl(uri) &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!context.mounted) return;
    if (!opened) {
      await _shareTextOnly(message);
    }
  }

  static Future<void> _shareSms(
    BuildContext context,
    String message,
    Uint8List? imageBytes,
    String itemName,
  ) async {
    if (imageBytes != null || PlatformFileOutput.isMobile) {
      await _shareWithImage(message, imageBytes, itemName);
      return;
    }

    final uri = Uri.parse('sms:?body=${Uri.encodeComponent(message)}');
    final opened =
        await canLaunchUrl(uri) &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!context.mounted) return;
    if (!opened) {
      await _shareTextOnly(message);
    }
  }

  static Future<void> _shareTextOnly(String message) async {
    await SharePlus.instance.share(ShareParams(text: message));
  }

  static Future<void> _shareWithImage(
    String message,
    Uint8List? imageBytes,
    String itemName,
  ) async {
    if (imageBytes == null) {
      await _shareTextOnly(message);
      return;
    }

    final mime = _mimeTypeForBytes(imageBytes);
    final extension = mime == 'image/png' ? 'png' : 'jpg';
    final filename = _safeFilename(itemName, extension);

    await PlatformFileOutput.shareMediaFromTemp(
      filename: filename,
      bytes: imageBytes,
      mimeType: mime,
      text: message,
      extension: extension,
    );
  }

  static Future<List<ItemImageModel>> _loadItemImages(
    WidgetRef ref,
    String itemId,
  ) async {
    try {
      return await ref.read(itemImagesProvider(itemId).future);
    } on Object {
      return ref.read(itemImagesProvider(itemId)).asData?.value ?? const [];
    }
  }

  static Future<Uint8List?> _loadShareImageBytes(
    WidgetRef ref, {
    required InventoryItem item,
    required List<ItemImageModel> images,
  }) async {
    final primary = _primaryImage(images);
    final url = primary != null
        ? normalizeImageUrl(primary.urlForDetail())
        : normalizeImageUrl(item.primaryImageUrl);
    if (url == null) return null;

    String? cacheKey;
    final mediaAssetId = primary?.mediaAssetId;
    if (mediaAssetId != null && mediaAssetId.trim().isNotEmpty) {
      cacheKey = buildImageCacheKey(
        mediaAssetId: mediaAssetId,
        displayContext: ImageDisplayContext.detail,
        fallbackUrl: url,
      );
    }

    return ref.read(imageServiceProvider).getBytes(url, cacheKey: cacheKey);
  }

  static ItemImageModel? _primaryImage(List<ItemImageModel> images) {
    if (images.isEmpty) return null;
    return images.where((image) => image.isPrimary).firstOrNull ??
        images.sorted((a, b) => a.sortOrder.compareTo(b.sortOrder)).firstOrNull;
  }

  static String _formatMoney(double? amount) => _currency.format(amount ?? 0);

  static String _safeFilename(String name, String extension) {
    final stem = name
        .trim()
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), '_');
    final base = stem.isEmpty ? 'item' : stem;
    return '$base.$extension';
  }

  static String _mimeTypeForBytes(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    return 'image/jpeg';
  }

  static void _showChannelFallbackSnackBar(
    BuildContext context,
    String channel,
  ) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Could not open $channel. Use the share window to pick an app.',
        ),
      ),
    );
  }
}
