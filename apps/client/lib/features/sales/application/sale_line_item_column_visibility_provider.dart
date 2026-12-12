import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/utils/item_batch_tracking_config.dart';
import 'package:billing_baba/features/settings/application/gst_tax_settings_provider.dart';
import 'package:billing_baba/features/sales/application/sale_transaction_totals_settings.dart';
import 'package:billing_baba/features/sales/models/sale_line_item_columns.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'sale_line_item_column_visibility_provider.g.dart';

/// Item-wise tax % / amount columns on transaction line grids (not bill-level tax).
final itemWiseTaxOnLineItemsProvider = Provider<bool>((ref) {
  final settings =
      ref.watch(itemSettingsProvider).value ?? ItemSettings.defaults();
  if (!settings.itemWiseTax) return false;
  if (!ref.watch(gstAllowsTransactionTaxesProvider)) return false;
  if (ref.watch(saleTransactionTotalsSettingsProvider).transactionWiseTax) {
    return false;
  }
  return true;
});

/// Whether a catalog item's saved tax rate (and the business fallback rate)
/// may be copied onto a transaction line. Off when GST is disabled (or under
/// composite scheme), or when there is neither item-wise nor bill-level tax,
/// so no hidden tax is ever charged.
final lineTaxFromItemsEnabledProvider = Provider<bool>((ref) {
  final settings =
      ref.watch(itemSettingsProvider).value ?? ItemSettings.defaults();
  return lineTaxFromItemsEnabled(
    itemWiseTax: settings.itemWiseTax,
    transactionWiseTax: ref
        .watch(saleTransactionTotalsSettingsProvider)
        .transactionWiseTax,
    gstAllowsTaxes: ref.watch(gstAllowsTransactionTaxesProvider),
  );
});

bool lineTaxFromItemsEnabled({
  required bool itemWiseTax,
  required bool transactionWiseTax,
  required bool gstAllowsTaxes,
}) {
  if (!gstAllowsTaxes) return false;
  return itemWiseTax || transactionWiseTax;
}

/// Tax % to put on a new line for a catalog item with [itemRate].
double lineTaxPercentForItem({
  required bool lineTaxEnabled,
  required double? itemRate,
}) => lineTaxEnabled ? (itemRate ?? 0) : 0;

/// Item-wise discount column on transaction line grids.
final itemWiseDiscountOnLineItemsProvider = Provider<bool>((ref) {
  final settings =
      ref.watch(itemSettingsProvider).value ?? ItemSettings.defaults();
  if (!settings.itemWiseDiscount) return false;
  if (ref
      .watch(saleTransactionTotalsSettingsProvider)
      .transactionWiseDiscount) {
    return false;
  }
  return true;
});

/// User column prefs merged with Item Settings (item-wise tax / discount).
final saleLineItemEffectiveColumnVisibilityProvider =
    Provider<SaleLineItemColumnVisibility>((ref) {
      final saved = ref.watch(saleLineItemColumnVisibilityStateProvider);
      final settings =
          ref.watch(itemSettingsProvider).value ?? ItemSettings.defaults();
      final allowsTaxes = ref.watch(gstAllowsTransactionTaxesProvider);
      return saved.applyItemSettings(
        itemWiseTax: settings.itemWiseTax,
        itemWiseDiscount: settings.itemWiseDiscount,
        allowsTransactionTaxes: allowsTaxes,
        serialTrackingEnabled: settings.vyapar.serialTrackingEnabled,
        batchTrackingEnabled: settings.vyapar.hasBatchTrackingFieldsConfigured,
        expiryTrackingEnabled: ref.watch(expiryTrackingEnabledProvider),
      );
    });

/// Persisted visibility for optional columns on the Add Sale line-items grid.
@Riverpod(keepAlive: true)
class SaleLineItemColumnVisibilityState
    extends _$SaleLineItemColumnVisibilityState {
  @override
  SaleLineItemColumnVisibility build() {
    ref.listen(currentBusinessProvider, (_, _) {
      ref.invalidateSelf();
    });
    _loadPreference();
    return SaleLineItemColumnVisibility.defaults;
  }

  String? get _storageKey {
    final businessId = ref.read(currentBusinessProvider)?.id;
    if (businessId == null || businessId.isEmpty) return null;
    return '${StorageKeys.saleLineItemColumnVisibility}_$businessId';
  }

  Future<void> _loadPreference() async {
    final key = _storageKey;
    if (key == null) return;

    final storage = await ref.read(storageServiceProvider.future);
    final raw = storage.read(key);
    final decoded = SaleLineItemColumnVisibility.decode(raw);
    if (decoded != state) {
      state = decoded;
    }
  }

  Future<void> _persist(SaleLineItemColumnVisibility visibility) async {
    final key = _storageKey;
    if (key == null) return;

    final storage = await ref.read(storageServiceProvider.future);
    await storage.write(key, visibility.encode());
  }

  void setVisibility(SaleLineItemColumnVisibility visibility) {
    state = visibility;
    _persist(visibility);
  }

  void toggleColumn(SaleLineItemColumn column) {
    setVisibility(state.toggle(column));
  }
}
