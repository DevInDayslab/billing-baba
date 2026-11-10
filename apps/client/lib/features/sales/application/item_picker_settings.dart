import 'package:billing_baba/features/sales/application/sale_line_item_table_settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Resolved flags for [ItemNameAutocompleteField] from Transaction settings.
class ItemPickerSettings {
  const ItemPickerSettings({
    required this.displayPurchasePrice,
    required this.showLast5SalePrice,
    required this.showLast5PurchasePrice,
  });

  final bool displayPurchasePrice;
  final bool showLast5SalePrice;
  final bool showLast5PurchasePrice;

  factory ItemPickerSettings.sale(WidgetRef ref) {
    final table = ref.watch(saleLineItemTableSettingsProvider);
    return ItemPickerSettings(
      displayPurchasePrice: table.displayPurchasePrice,
      showLast5SalePrice: table.showLast5SalePrice,
      showLast5PurchasePrice: false,
    );
  }

  factory ItemPickerSettings.purchase(WidgetRef ref) {
    final table = ref.watch(purchaseLineItemTableSettingsProvider);
    return ItemPickerSettings(
      displayPurchasePrice: true,
      showLast5SalePrice: false,
      showLast5PurchasePrice: table.showLast5PurchasePrice,
    );
  }
}
