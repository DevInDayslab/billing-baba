import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:billing_baba/features/inventory/application/inventory_share_card_renderer.dart';
import 'package:billing_baba/features/inventory/application/inventory_stock_calculator.dart';
import 'package:billing_baba/features/inventory/application/item_images_provider.dart';
import 'package:billing_baba/features/inventory/models/item_image_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_discount.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_detail_header.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_share_details_dialog.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_stock_utils.dart';
import 'package:billing_baba/shared/image/image_service.dart';
import 'package:billing_baba/shared/image/image_urls.dart';
import 'package:billing_baba/shared/media/image_display_context.dart';
import 'package:billing_baba/shared/utils/output_error_mapper.dart';
import 'package:billing_baba/shared/utils/platform_file_output.dart';
import 'package:billing_baba/shared/utils/whatsapp_launcher.dart';
import 'package:billing_baba/shared/widgets/share_menu_button.dart';
import 'package:collection/collection.dart';
import 'package:path/path.dart' as p;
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
  /// Aligned (label, value) pairs for the selected details, in display order.
  /// The name is returned separately because it is the card / message title.
  static List<ShareCardRow> buildRows({
    required InventoryItem item,
    required InventoryDetailHeaderMode mode,
    Set<InventoryShareField>? fields,
    ItemStockMetrics? stockMetrics,
    String? categoryName,
  }) {
    bool on(InventoryShareField f) => fields == null || fields.contains(f);
    final metrics =
        stockMetrics ?? InventoryStockCalculator.metricsFromItem(item);
    final rows = <ShareCardRow>[];

    final mrp = item.mrp ?? 0;
    if (on(InventoryShareField.mrp) && mrp > 0) {
      rows.add((label: 'MRP', value: _formatMoney(mrp)));
    }
    if (on(InventoryShareField.discount) && mrp > 0) {
      final percent = ItemPricingDiscount.percentFromMrp(
        mrp: mrp,
        salePrice: item.salePrice ?? 0,
      );
      if (percent > 0) {
        rows.add((
          label: 'Discount',
          value:
              '${percent.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}%',
        ));
      }
    }
    if (on(InventoryShareField.salePrice)) {
      rows.add((
        label: 'Sale Price',
        value: '${_formatMoney(item.salePrice)}${item.salePriceTaxSuffix}',
      ));
    }
    if (on(InventoryShareField.purchasePrice)) {
      rows.add((
        label: 'Purchase Price',
        value:
            '${_formatMoney(item.purchasePrice)}${item.purchasePriceTaxSuffix}',
      ));
    }
    if (mode == InventoryDetailHeaderMode.product &&
        on(InventoryShareField.stockQuantity)) {
      rows.add((
        label: 'Stock Quantity',
        value: formatQuantityValue(metrics.physicalQuantity),
      ));
    }
    if (mode == InventoryDetailHeaderMode.service &&
        on(InventoryShareField.category)) {
      rows.add((label: 'Category', value: displayOrDash(categoryName)));
    }
    if (on(InventoryShareField.unit)) {
      final unit = item.baseUnitShortName?.trim() ?? '';
      if (unit.isNotEmpty || mode == InventoryDetailHeaderMode.service) {
        rows.add((label: 'Unit', value: displayOrDash(unit)));
      }
    }
    if (on(InventoryShareField.barcode) &&
        (item.barcode?.trim().isNotEmpty ?? false)) {
      rows.add((label: 'Barcode', value: item.barcode!.trim()));
    }
    if (on(InventoryShareField.description) &&
        (item.description?.trim().isNotEmpty ?? false)) {
      rows.add((label: 'Description', value: item.description!.trim()));
    }
    return rows;
  }

  /// Plain-text version of the details (used when no image is shared).
  static String buildMessage({
    required InventoryItem item,
    required InventoryDetailHeaderMode mode,
    Set<InventoryShareField>? fields,
    ItemStockMetrics? stockMetrics,
    String? categoryName,
  }) {
    final rows = buildRows(
      item: item,
      mode: mode,
      fields: fields,
      stockMetrics: stockMetrics,
      categoryName: categoryName,
    );
    return inventoryShareMessage(
      fields == null || fields.contains(InventoryShareField.name)
          ? item.name
          : null,
      rows,
    );
  }

  /// Asks how and what to share (with a live preview), then sends either ONE
  /// image card (photo + details) or the details as text plus the photo as a
  /// separate image.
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
      final images = await _loadItemImages(ref, item.id);
      final hasImage =
          images.isNotEmpty || normalizeImageUrl(item.primaryImageUrl) != null;
      final imageBytes = hasImage
          ? await _loadShareImageBytes(ref, item: item, images: images)
          : null;

      List<ShareCardRow> rowsFor(Set<InventoryShareField> fields) => buildRows(
        item: item,
        mode: mode,
        fields: fields,
        stockMetrics: stockMetrics,
        categoryName: categoryName,
      );

      if (!context.mounted) return;
      final selection = await showInventoryShareDetailsDialog(
        context,
        item: item,
        channelLabel: channel.label,
        fields: inventoryShareFieldsFor(mode, hasImage: imageBytes != null),
        rowsFor: rowsFor,
        imageBytes: imageBytes,
      );
      if (selection == null || !context.mounted) return;

      final rows = rowsFor(selection.fields);
      final titled = selection.fields.contains(InventoryShareField.name);
      final message = inventoryShareMessage(titled ? item.name : null, rows);

      if (!selection.includesImage || imageBytes == null) {
        if (message.isEmpty) return;
        await _sendText(context, channel, message, item.name);
        return;
      }

      final separate = selection.mode == InventoryShareMode.separate;
      final Uint8List outgoing;
      if (separate) {
        outgoing = imageBytes;
      } else {
        outgoing = await InventoryShareCardRenderer.render(
          title: titled ? item.name.trim() : null,
          rows: rows,
          imageBytes: imageBytes,
        );
      }
      final caption = separate ? message : '';
      if (!context.mounted) return;

      // Desktop: skip the OS share window. Copy the image, tell the user what
      // will happen, open the chosen app (WhatsApp app if installed, otherwise
      // WhatsApp Web) and paste it into the chat.
      if (!PlatformFileOutput.isMobile &&
          await _copyImageToClipboard(outgoing)) {
        if (!context.mounted) return;
        final proceed = await _confirmDesktopShare(context, channel);
        if (!proceed || !context.mounted) return;
        // A non-empty text makes WhatsApp open its chat / contact picker; a
        // single space is invisible and is not sent as a message.
        await _sendText(
          context,
          channel,
          caption.isEmpty ? ' ' : caption,
          item.name,
        );
        if (channel == ShareChannel.whatsApp) {
          unawaited(_pasteIntoForegroundWindow());
        }
        return;
      }

      if (!context.mounted) return;
      if (separate && caption.isNotEmpty) {
        await _sendText(context, channel, caption, item.name);
        if (!context.mounted) return;
        final next = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Details sent'),
            content: const Text('Now send the item image as a second message?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Skip'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Send image'),
              ),
            ],
          ),
        );
        if (next != true) return;
      }
      await _sendImage(outgoing, item.name);
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(OutputErrorMapper.exportMessage(error))),
      );
    }
  }

  /// Tells the user exactly what is about to happen before leaving the app.
  static Future<bool> _confirmDesktopShare(
    BuildContext context,
    ShareChannel channel,
  ) async {
    final name = channel.label;
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Image copied to clipboard'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'The image is ready. Here is what happens next:',
              ),
              const SizedBox(height: 12),
              for (final (i, step) in [
                if (channel == ShareChannel.whatsApp)
                  'WhatsApp opens: the desktop app if it is installed, '
                      'otherwise WhatsApp Web in your browser.'
                else
                  '$name opens in a new window.',
                'Choose the person or group you want to send it to.',
                if (channel == ShareChannel.whatsApp)
                  'After a few seconds the image is pasted for you. If it '
                      'does not appear, click the message box and press '
                      'Ctrl+V.'
                else
                  'Click the message area and press Ctrl+V to paste the image.',
                'Press Send.',
              ].indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 11,
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(step)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('Open $name'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  static Future<void> _sendText(
    BuildContext context,
    ShareChannel channel,
    String? message,
    String itemName,
  ) async {
    if (message == null) return;
    switch (channel) {
      case ShareChannel.whatsApp:
        final opened = await WhatsAppLauncher.openChat(message: message);
        if (!context.mounted || opened) return;
        if (message.isNotEmpty) await _shareTextOnly(message);
        if (!context.mounted) return;
        _showChannelFallbackSnackBar(context, 'WhatsApp');
      case ShareChannel.email:
        final subject = Uri.encodeComponent('Item: ${itemName.trim()}');
        final body = Uri.encodeComponent(message);
        await _launchOrShare(
          Uri.parse('mailto:?subject=$subject&body=$body'),
          message,
        );
      case ShareChannel.sms:
        await _launchOrShare(
          Uri.parse('sms:?body=${Uri.encodeComponent(message)}'),
          message,
        );
    }
  }

  static Future<void> _launchOrShare(Uri uri, String message) async {
    final opened =
        await canLaunchUrl(uri) &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && message.isNotEmpty) await _shareTextOnly(message);
  }

  static Future<void> _shareTextOnly(String message) async {
    await SharePlus.instance.share(ShareParams(text: message));
  }

  /// Windows only: puts the image on the clipboard so it can be pasted (Ctrl+V)
  /// into WhatsApp / mail, which works where the share window does not.
  static Future<bool> _copyImageToClipboard(Uint8List bytes) async {
    if (!Platform.isWindows) return false;
    try {
      final extension = _mimeTypeForBytes(bytes) == 'image/png' ? 'png' : 'jpg';
      final file = File(
        p.join(Directory.systemTemp.path, 'billing_baba_share.$extension'),
      );
      await file.writeAsBytes(bytes, flush: true);
      final path = file.path.replaceAll("'", "''");
      final script =
          'Add-Type -AssemblyName System.Windows.Forms,System.Drawing;'
          "\$i=[System.Drawing.Image]::FromFile('$path');"
          '[System.Windows.Forms.Clipboard]::SetImage(\$i);\$i.Dispose()';
      final result = await Process.run('powershell', [
        '-NoProfile',
        '-STA',
        '-Command',
        script,
      ]);
      return result.exitCode == 0;
    } on Object {
      return false;
    }
  }

  /// Windows: after WhatsApp (app or web) has had time to open its chat, sends
  /// Ctrl+V to the focused window so the copied image lands in the composer.
  static Future<void> _pasteIntoForegroundWindow() async {
    if (!Platform.isWindows) return;
    await Future<void>.delayed(const Duration(seconds: 5));
    try {
      await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        r"(New-Object -ComObject WScript.Shell).SendKeys('^v')",
      ]);
    } on Object {
      // Best effort; the user can still press Ctrl+V manually.
    }
  }

  /// Shares the image on its own (no caption) so it is a separate message.
  static Future<void> _sendImage(Uint8List? imageBytes, String itemName) async {
    if (imageBytes == null) return;
    final mime = _mimeTypeForBytes(imageBytes);
    final extension = mime == 'image/png' ? 'png' : 'jpg';
    await PlatformFileOutput.shareMediaFromTemp(
      filename: _safeFilename(itemName, extension),
      bytes: imageBytes,
      mimeType: mime,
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
