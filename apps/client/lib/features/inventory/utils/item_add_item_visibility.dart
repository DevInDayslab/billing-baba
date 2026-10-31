import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/models/item_vyapar_settings.dart';
import 'package:billing_baba/features/inventory/utils/item_batch_tracking_config.dart';
import 'package:billing_baba/features/inventory/utils/item_vyapar_label_codec.dart';

/// Add Item tab identifiers (stable across desktop/mobile).
enum AddItemTabId {
  pricing,
  tierPricing,
  stock,
  productDescription,
  onlineStore,
  manufacturing,
  alternatives,
  suppliers,
}

extension AddItemTabIdX on AddItemTabId {
  String get label => switch (this) {
    AddItemTabId.pricing => 'Pricing',
    AddItemTabId.tierPricing => 'Tier Pricing',
    AddItemTabId.stock => 'Stock',
    AddItemTabId.productDescription => 'Product Description',
    AddItemTabId.onlineStore => 'Online Store',
    AddItemTabId.manufacturing => 'Manufacturing',
    AddItemTabId.alternatives => 'Alternatives',
    AddItemTabId.suppliers => 'Suppliers',
  };
}

/// Resolved visibility for Add Item driven by [ItemSettings].
class ItemAddItemVisibility {
  const ItemAddItemVisibility({
    required this.showMrp,
    required this.showMrpSaleDiscount,
    required this.showMrpWholesaleDiscount,
    required this.showCalculateTaxBasedOnMrp,
    required this.mrpLabel,
    required this.showSalePriceDiscount,
    required this.showTaxRate,
    required this.showAdditionalCess,
    required this.showBatchTrackingSelector,
    required this.showSerialTrackingSelector,
    required this.serialFieldLabel,
    required this.enabledCustomFieldSlots,
    required this.productTabs,
    required this.serviceTabs,
  });

  final bool showMrp;
  final bool showMrpSaleDiscount;
  final bool showMrpWholesaleDiscount;
  final bool showCalculateTaxBasedOnMrp;
  final String mrpLabel;
  final bool showSalePriceDiscount;
  final bool showTaxRate;
  final bool showAdditionalCess;
  final bool showBatchTrackingSelector;
  final bool showSerialTrackingSelector;
  final String serialFieldLabel;
  final List<int> enabledCustomFieldSlots;
  final List<AddItemTabId> productTabs;
  final List<AddItemTabId> serviceTabs;

  List<AddItemTabId> tabsFor(ItemType type) =>
      type == ItemType.product ? productTabs : serviceTabs;

  bool get hasEnabledCustomFields => enabledCustomFieldSlots.isNotEmpty;

  factory ItemAddItemVisibility.fromSettings(ItemSettings settings) {
    final v = settings.vyapar;
    final enabledCustom = <int>[];
    for (var i = 0; i < ItemFieldCatalog.customFieldCount; i++) {
      if (v.customFieldAt(i).enabled) enabledCustom.add(i);
    }

    final productTabs = <AddItemTabId>[
      AddItemTabId.pricing,
      if (settings.wholesalePrice) AddItemTabId.tierPricing,
      if (settings.stockMaintenance) AddItemTabId.stock,
      AddItemTabId.productDescription,
      AddItemTabId.onlineStore,
      if (settings.manufacturing) AddItemTabId.manufacturing,
      AddItemTabId.alternatives,
      AddItemTabId.suppliers,
    ];

    return ItemAddItemVisibility(
      showMrp: v.mrpEnabled,
      showMrpSaleDiscount: v.mrpEnabled && v.calculateSalePriceFromMrpDisc,
      showMrpWholesaleDiscount:
          v.mrpEnabled &&
          v.calculateSalePriceFromMrpDisc &&
          settings.wholesalePrice,
      showCalculateTaxBasedOnMrp: v.mrpEnabled && settings.itemWiseTax,
      mrpLabel: ItemVyaparLabelCodec.resolve(
        v.mrpLabel,
        ItemVyaparDefaultLabels.mrp,
      ),
      showSalePriceDiscount: settings.itemWiseDiscount,
      showTaxRate: settings.itemWiseTax,
      showAdditionalCess: settings.additionalCess,
      showBatchTrackingSelector:
          v.hasBatchTrackingFieldsConfigured && !v.serialTrackingEnabled,
      showSerialTrackingSelector: v.serialTrackingEnabled,
      serialFieldLabel: ItemVyaparLabelCodec.resolve(
        v.serialFieldLabel,
        ItemVyaparDefaultLabels.serial,
      ),
      enabledCustomFieldSlots: enabledCustom,
      productTabs: productTabs,
      serviceTabs: const [
        AddItemTabId.pricing,
        AddItemTabId.onlineStore,
      ],
    );
  }
}

extension ItemSettingsAddItemVisibility on ItemSettings {
  ItemAddItemVisibility get addItemVisibility =>
      ItemAddItemVisibility.fromSettings(this);
}
