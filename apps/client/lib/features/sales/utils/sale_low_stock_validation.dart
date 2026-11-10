import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Item display names that will be at or below minimum stock after this sale.
List<String> collectSaleItemsGoingBelowMinStock(
  WidgetRef ref,
  List<SaleLineItem> items,
) {
  if (!ref.read(showLowStockDialogEnabledProvider)) {
    return const [];
  }

  final inventory = ref.read(inventoryItemListProvider);
  final byId = {for (final item in inventory) item.id: item};

  final qtyByItemId = <String, double>{};
  final nameByItemId = <String, String>{};

  for (final line in items) {
    if (line.qty <= 0) continue;
    final itemId = line.itemId?.trim();
    if (itemId == null || itemId.isEmpty) continue;
    qtyByItemId[itemId] = (qtyByItemId[itemId] ?? 0) + line.qty;
    final lineName = line.itemName.trim();
    nameByItemId[itemId] = lineName.isNotEmpty
        ? lineName
        : (byId[itemId]?.name ?? itemId);
  }

  final affected = <String>[];
  for (final entry in qtyByItemId.entries) {
    final item = byId[entry.key];
    if (item == null || item.type == ItemType.service) continue;

    final reorder = item.reorderLevel;
    if (reorder == null || reorder <= 0) continue;

    final onHand = item.availableForSale ?? item.quantity;
    if (onHand == null) continue;

    final projected = onHand - entry.value;
    if (projected <= reorder) {
      affected.add(nameByItemId[entry.key] ?? item.name);
    }
  }

  affected.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return affected;
}
