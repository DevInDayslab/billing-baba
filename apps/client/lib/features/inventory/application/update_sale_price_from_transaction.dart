import 'package:billing_baba/features/inventory/application/barcode_import_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/requests/item_requests.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_tax_codec.dart';
import 'package:billing_baba/features/sales/data/sales_document_payload_builder.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One catalog item rate taken from a finalized sale line.
typedef SaleTxnItemPrice = ({
  String itemId,
  double pricePerUnit,
  bool priceIsTaxInclusive,
});

/// Item Settings → Update sale price from transaction: push line rates to inventory.
Future<void> applyUpdateSalePriceFromTransaction(
  Ref ref, {
  required Iterable<SaleTxnItemPrice> lines,
}) async {
  final settings = ref.read(itemSettingsProvider).value;
  if (settings == null || !settings.updateSalePriceFromTxn) return;
  if (!ref.mounted) return;

  final latestByItem = <String, SaleTxnItemPrice>{};
  for (final line in lines) {
    final itemId = line.itemId.trim();
    if (itemId.isEmpty || line.pricePerUnit <= 0) continue;
    latestByItem[itemId] = line;
  }
  if (latestByItem.isEmpty) return;

  final catalog = ref.read(inventoryItemListProvider);
  final byId = {for (final item in catalog) item.id: item};

  final repository = await ref.read(inventoryRepositoryProvider.future);

  for (final entry in latestByItem.entries) {
    final itemId = entry.key;
    final txn = entry.value;
    final current = byId[itemId];
    if (!_shouldUpdateCatalogPrice(current, txn)) continue;

    try {
      if (txn.priceIsTaxInclusive && current?.salePriceTaxInclusive == true) {
        final detail = await repository.getItem(itemId);
        final merged = Map<String, String>.from(
          ItemPricingTaxCodec.decodeAllStringFields(detail.customFields),
        );
        ItemPricingTaxCodec.setGstInclusiveSalePrice(merged, txn.pricePerUnit);
        await repository.updateItem(
          itemId,
          UpdateItemRequest(
            salePrice: money(txn.pricePerUnit),
            customFields: merged,
          ),
        );
      } else {
        await repository.updateItem(
          itemId,
          UpdateItemRequest(salePrice: money(txn.pricePerUnit)),
        );
      }
    } on Object {
      // Best-effort; sale must not fail if catalog write fails.
    }
  }

  if (ref.mounted) {
    await ref.read(inventoryItemsProvider.notifier).refresh();
  }
}

bool _shouldUpdateCatalogPrice(InventoryItem? item, SaleTxnItemPrice txn) {
  if (item == null) return true;

  const epsilon = 0.0001;
  if (txn.priceIsTaxInclusive && item.salePriceTaxInclusive == true) {
    final gst = item.gstInclusiveSalePrice ?? item.salePrice ?? 0;
    return (txn.pricePerUnit - gst).abs() > epsilon;
  }
  return (txn.pricePerUnit - (item.salePrice ?? 0)).abs() > epsilon;
}

Iterable<SaleTxnItemPrice> saleTxnPricesFromSaleLines(
  Iterable<SaleLineItem> items,
) {
  return [
    for (final line in items)
      if (line.itemId != null && line.itemId!.isNotEmpty)
        (
          itemId: line.itemId!,
          pricePerUnit: line.pricePerUnit,
          priceIsTaxInclusive: line.priceIsTaxInclusive,
        ),
  ];
}
