import 'dart:async';

import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_item_serial_no_dialog.dart';
import 'package:billing_baba/core/network/api_validation_exception.dart';
import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/theme/app_scroll_behavior.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/application/commerce_settings_provider.dart';
import 'package:billing_baba/shared/utils/desktop_global_text_selection_fix.dart';
import 'package:billing_baba/features/gst_reference/models/hsn_sac_entry.dart';
import 'package:billing_baba/features/gst_reference/presentation/select_hsn_sac_dialog.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:billing_baba/features/inventory/application/add_item_form_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_brands_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_error_mapper.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/license_required_exception.dart';
import 'package:billing_baba/features/licensing/presentation/license_required_ui.dart';
import 'package:billing_baba/features/licensing/presentation/subscription_required_dialog.dart';
import 'package:billing_baba/features/inventory/application/inventory_godowns_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_item_list_merge.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_providers.dart';
import 'package:billing_baba/features/inventory/application/inventory_service.dart';
import 'package:billing_baba/features/inventory/application/inventory_units_provider.dart';
import 'package:billing_baba/features/inventory/application/item_bom_provider.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/application/item_suppliers_provider.dart';
import 'package:billing_baba/features/inventory/application/item_tier_prices_provider.dart';
import 'package:billing_baba/features/inventory/application/rack_shelf_employee_provider.dart';
import 'package:billing_baba/features/inventory/application/rack_stock_image_warmup.dart';
import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/brand_model.dart';
import 'package:billing_baba/features/inventory/models/category_model.dart';
import 'package:billing_baba/features/inventory/models/dto/item_summary_dto.dart';
import 'package:billing_baba/features/inventory/models/item_image_model.dart';
import 'package:billing_baba/features/inventory/models/pending_gallery_media.dart';
import 'package:billing_baba/features/inventory/models/item_location_history_model.dart';
import 'package:billing_baba/features/inventory/models/item_location_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/models/tier_price_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/add_item_product_images_section.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/desktop_add_item_image_editor_dialog.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/duplicate_item_name_dialog.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/reorderable_item_gallery_strip.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/alternatives_section.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/general_information_section.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/manufacturing_section.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/online_store_section.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/pricing_section.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/product_description_section.dart';
import 'package:billing_baba/features/inventory/models/opening_stock_batch_row.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/add_opening_stock_batches_dialog.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/item_batch_tracking_selector.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/stock_section.dart';
import 'package:billing_baba/features/inventory/utils/item_batch_tracking_config.dart';
import 'package:billing_baba/features/inventory/utils/item_inventory_tracking_codec.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:billing_baba/shared/widgets/maintained_tab_switcher.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/suppliers_section.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/tier_pricing_section.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_side_panel.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_settings_sheet.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/rack_shelf_section.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/select_unit_dialog.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/screens/mobile_barcode_scanner_screen.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/screens/mobile_item_image_preview_screen.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/screens/mobile_item_manufacturing_screen.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_footer.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_general_section.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_header.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_image_strip.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_online_store_section.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_pricing_section.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_product_description_section.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_stock_section.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_tab_bar.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_tier_pricing_section.dart';
import 'package:billing_baba/features/inventory/presentation/shared/item_custom_fields_section.dart';
import 'package:billing_baba/features/inventory/presentation/shared/item_gallery_media_utils.dart';
import 'package:billing_baba/features/inventory/presentation/shared/item_image_pick_crop.dart';
import 'package:billing_baba/features/inventory/presentation/shared/pick_item_gallery_media.dart';
import 'package:billing_baba/features/inventory/utils/item_add_item_visibility.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_discount.dart';
import 'package:billing_baba/features/inventory/utils/item_custom_fields_codec.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_form_codec.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_tax_codec.dart';
import 'package:billing_baba/features/inventory/utils/item_tax_rate.dart';
import 'package:billing_baba/features/inventory/utils/item_tax_rate_preference.dart';
import 'package:billing_baba/features/inventory/utils/item_quantity_input.dart';
import 'package:billing_baba/features/inventory/utils/item_unit_qty_conversion.dart';
import 'package:billing_baba/shared/constants/item_quantity_limits.dart';
import 'package:billing_baba/features/inventory/utils/rack_location_capacity.dart';
import 'package:billing_baba/features/inventory/utils/min_wholesale_qty_units.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/pricing/models/price_tier.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_single_date_picker.dart';
import 'package:billing_baba/shared/image/image_service.dart';
import 'package:billing_baba/shared/media/prepare_media_upload_bytes.dart';
import 'package:billing_baba/shared/media/rack_photo_stamp.dart';
import 'package:billing_baba/shared/widgets/close_form_dialog.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:billing_baba/shared/widgets/transaction_success_toast.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _cardBorder = Color(0xFFE0E0E0);
const _upperSectionCollapseDuration = Duration(milliseconds: 250);
const _upperSectionCollapseCurve = Curves.easeInOut;

/// Tab row + underline indicator + divider (TabBar divider disabled).
const _desktopPinnedTabBarExtent = 44.0;
const _tabActiveColor = Color(0xFFD32F2F);
const _mobileAddItemHeaderHeight = 84.0;

int _tierRowCounter = 0;

String _nextTierRowId() {
  _tierRowCounter += 1;
  return 'tier_row_$_tierRowCounter';
}

/// Wider/taller than default ERP modals — Add Item has many tabs and fields.
const _addItemDialogWidth = 1280.0;
const _addItemDialogMaxWidth = 1320.0;
const _addItemDialogMaxHeightFactor = 0.93;

Future<InventoryItem?> showAddItemDialog(
  BuildContext context, {
  ItemType initialType = ItemType.product,
  InventoryItem? editItem,
  InventoryItem? cloneFrom,
}) {
  if (AppPlatform.current.isMobile) {
    return Navigator.of(context).push<InventoryItem>(
      MaterialPageRoute(
        builder: (context) => AddItemDialog(
          initialType: initialType,
          editItem: editItem,
          cloneFrom: cloneFrom,
          fullPage: true,
        ),
      ),
    );
  }

  return showFormDialog<InventoryItem>(
    context: context,
    maxWidth: _addItemDialogMaxWidth,
    maxHeightFactor: _addItemDialogMaxHeightFactor,
    child: AddItemDialog(
      initialType: initialType,
      editItem: editItem,
      cloneFrom: cloneFrom,
    ),
  );
}

class AddItemDialog extends ConsumerStatefulWidget {
  const AddItemDialog({
    this.initialType = ItemType.product,
    this.editItem,
    this.cloneFrom,
    this.fullPage = false,
    super.key,
  });

  final ItemType initialType;
  final InventoryItem? editItem;

  /// Prefills the form from this item but saves as a brand-new item
  /// (no barcode, opening stock, serials or location carried over).
  final InventoryItem? cloneFrom;
  final bool fullPage;

  @override
  ConsumerState<AddItemDialog> createState() => _AddItemDialogState();
}

class _AddItemDialogState extends ConsumerState<AddItemDialog>
    with TickerProviderStateMixin {
  late TabController _tabController;
  final _asOfDatePickerKey = GlobalKey<SaleSingleDatePickerAnchorState>();
  final _itemNameController = TextEditingController();
  final _shortNameController = TextEditingController();
  final _aliasController = TextEditingController();
  final _searchKeywordsController = TextEditingController();
  final _hsnController = TextEditingController();
  final _itemCodeController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _salePriceController = TextEditingController();
  final _mrpController = TextEditingController();
  final _mrpSaleDiscountController = TextEditingController();
  final _mrpWholesaleDiscountController = TextEditingController();
  final _salePriceDiscountController = TextEditingController();
  final _wholesalePriceController = TextEditingController();
  final _onlineStoreWholesalePriceController = TextEditingController();
  final _minWholesaleQtyController = TextEditingController();
  final _openingQtyController = TextEditingController();
  final _atPriceController = TextEditingController();
  final _minStockController = TextEditingController();
  final _locationController = TextEditingController();
  final _rackCapacityController = TextEditingController();
  final _rackEmployeeController = TextEditingController();
  final _onlineStorePriceController = TextEditingController();
  bool _onlineSameAsSale = false;
  final _onlineStoreDescriptionController = TextEditingController();
  final _additionalCessController = TextEditingController();
  final List<TextEditingController> _customFieldControllers = List.generate(
    ItemCustomFieldsCodec.slotCount,
    (_) => TextEditingController(),
  );
  String? _tabLayoutSignature;
  int _tabSlideDirection = 1;
  final Map<String, TextEditingController> _rawMaterialControllers = {};
  final Map<String, TextEditingController> _additionalCostControllers = {};
  final Map<String, TextEditingController> _tierPriceControllers = {};
  final _primaryImageUrlController = TextEditingController();
  final List<PendingGalleryMedia> _pendingItemPhotos = [];
  final _mobileFormScrollController = ScrollController();
  bool _isSaving = false;
  bool _allowPop = false;
  bool _isClosing = false;
  bool _formDetailsExpanded = true;

  /// Set after first successful save in Add Item flow when the dialog stays open.
  String? _savedItemId;
  String? _rackLocationId;
  String? _rackPhotoUrl;
  DateTime? _rackLastUpdatedAt;
  DateTime? _rackPhotoTakenAt;
  List<ItemLocationHistoryModel> _rackHistory = const [];
  Uint8List? _pendingRackPhoto;
  Uint8List? _pendingRackPhotoRaw;
  String _initialRackLocation = '';
  int _initialRackCapacity = 0;
  String? _rackEmployeeError;
  double _initialOpeningQty = 0;

  String? get _rackShelfItemId => widget.editItem?.id ?? _savedItemId;

  String get _closeFormTitle =>
      widget.editItem != null ? 'Close Item' : 'Close Add Item';

  bool _hasUnsavedChanges() {
    final form = ref.read(addItemFormProvider);
    if (form.isDirty) return true;
    if (_pendingItemPhotos.isNotEmpty) return true;
    if (_pendingRackPhoto != null) return true;
    return false;
  }

  Future<void> _requestClose() async {
    if (_isClosing || _allowPop || _isSaving) return;
    _isClosing = true;
    try {
      if (_hasUnsavedChanges()) {
        final confirmed = await showCloseFormDialog(
          context,
          title: _closeFormTitle,
        );
        if (!confirmed || !mounted) return;
      }
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    } finally {
      _isClosing = false;
    }
  }

  void _popDialog([InventoryItem? result]) {
    _allowPop = true;
    Navigator.of(context).pop(result);
  }

  Widget _wrapWithCloseGuard(Widget child) {
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _requestClose();
      },
      child: child,
    );
  }

  bool get _isMobileFullPage => widget.fullPage && AppPlatform.current.isMobile;

  double get _headerHeight {
    if (_isMobileFullPage) return 0;
    if (AppPlatform.current.isMobile) return _mobileAddItemHeaderHeight;
    return FormSpacing.headerHeight;
  }

  List<AddItemTabId> _visibleTabs(ItemSettings settings, ItemType type) {
    return settings.addItemVisibility.tabsFor(type);
  }

  String _tabLayoutSignatureFor(ItemSettings settings, ItemType type) {
    final tabs = _visibleTabs(settings, type);
    return '${type.name}:${tabs.map((t) => t.name).join('|')}';
  }

  void _ensureTabController(ItemSettings settings, ItemType type) {
    final signature = _tabLayoutSignatureFor(settings, type);
    final tabs = _visibleTabs(settings, type);
    if (tabs.isEmpty) return;
    if (_tabLayoutSignature == signature &&
        _tabController.length == tabs.length) {
      return;
    }
    _tabLayoutSignature = signature;
    final form = ref.read(addItemFormProvider);
    final nextIndex = form.activeTab.clamp(0, tabs.length - 1);
    final oldController = _tabController..removeListener(_onTabChanged);
    final newController = TabController(
      length: tabs.length,
      vsync: this,
      initialIndex: nextIndex,
    )..addListener(_onTabChanged);
    if (form.activeTab != nextIndex) {
      ref.read(addItemFormProvider.notifier).setActiveTab(nextIndex);
    }
    setState(() => _tabController = newController);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      oldController.dispose();
    });
  }

  AddItemTabId _tabIdAt(ItemSettings settings, ItemType type, int index) {
    final tabs = _visibleTabs(settings, type);
    if (tabs.isEmpty) return AddItemTabId.pricing;
    return tabs[index.clamp(0, tabs.length - 1)];
  }

  TextEditingController _customFieldController(int index) {
    return _customFieldControllers[index.clamp(
      0,
      _customFieldControllers.length - 1,
    )];
  }

  void _syncCustomFieldControllers(List<String> values) {
    for (var i = 0; i < _customFieldControllers.length; i++) {
      final text = i < values.length ? values[i] : '';
      if (_customFieldControllers[i].text != text) {
        _customFieldControllers[i].text = text;
      }
    }
  }

  List<String> _mobileTabLabels(ItemSettings settings, ItemType type) {
    return _visibleTabs(settings, type).map((t) => t.label).toList();
  }

  InventoryUnit? _selectedBaseUnit() {
    final form = ref.read(addItemFormProvider);
    final units = ref.read(unitsProvider);
    if (form.baseUnitId == null) return null;
    return units.where((unit) => unit.id == form.baseUnitId).firstOrNull;
  }

  void _applyDefaultRackEmployeeIfEmpty() {
    final defaultLabel = ref.read(rackShelfDefaultEmployeeLabelProvider);
    if (defaultLabel == null || defaultLabel.isEmpty) return;
    if (_rackEmployeeController.text.trim().isNotEmpty) return;
    _rackEmployeeController.text = defaultLabel;
  }

  void _resetRackEmployeeToDefault() {
    final defaultLabel = ref.read(rackShelfDefaultEmployeeLabelProvider);
    if (defaultLabel == null || defaultLabel.isEmpty) {
      _rackEmployeeController.clear();
      return;
    }
    _rackEmployeeController.text = defaultLabel;
  }

  @override
  void initState() {
    super.initState();
    final defaultSettings = ItemSettings.defaults();
    _tabLayoutSignature = _tabLayoutSignatureFor(
      defaultSettings,
      widget.initialType,
    );
    _tabController = TabController(
      length: _visibleTabs(defaultSettings, widget.initialType).length,
      vsync: this,
    );
    _tabController.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.editItem != null) {
        unawaited(_hydrateEditItem(widget.editItem!));
      } else if (widget.cloneFrom != null) {
        unawaited(_hydrateEditItem(widget.cloneFrom!, clone: true));
      } else {
        final scope =
            ref.read(itemSettingsProvider).value?.itemTypeScope ??
            ItemTypeScope.productsAndServices;
        final type = !scope.allowsProducts
            ? ItemType.service
            : !scope.allowsServices
            ? ItemType.product
            : widget.initialType;
        ref.read(addItemFormProvider.notifier).setInitialType(type);
        if (type != widget.initialType) {
          ref
              .read(inventoryItemsTabIndexProvider.notifier)
              .selectForItemType(
                type,
              );
        }
        _ensureDefaultBaseUnit();
        _applyDefaultRackEmployeeIfEmpty();
        unawaited(_applyDefaultItemTaxRate());
      }
    });
  }

  Future<void> _applyDefaultItemTaxRate() async {
    try {
      final businessId = ref.read(currentBusinessProvider)?.id;
      if (businessId != null) {
        final pinned = await ItemTaxRatePreference.readPinned(businessId);
        if (pinned != null && pinned.isNotEmpty) {
          if (!mounted) return;
          ref.read(addItemFormProvider.notifier).setTaxRate(pinned);
          return;
        }
      }

      final commerce = await ref.read(commerceSettingsProvider.future);
      final defaultTax = commerce.defaultInvoiceTaxPercent;
      if (defaultTax == null || defaultTax <= 0) return;
      if (!mounted) return;
      ref
          .read(addItemFormProvider.notifier)
          .setTaxRate(ItemTaxRate.labelForPercent(defaultTax));
    } on Object {
      // Non-blocking default; user can set GST manually.
    }
  }

  void _ensureDefaultBaseUnit() {
    final form = ref.read(addItemFormProvider);
    if (form.baseUnitId != null) return;

    final units = ref.read(inventoryUnitsProvider).value ?? [];
    final defaultUnit = form.itemType == ItemType.service
        ? resolveDefaultServiceUnit(units)
        : resolveDefaultPcsUnit(units);
    if (defaultUnit == null) return;

    ref.read(addItemFormProvider.notifier).setUnits(baseUnitId: defaultUnit.id);
  }

  Future<void> _hydrateEditItem(
    InventoryItem item, {
    bool clone = false,
  }) async {
    // Warm gallery + list primary URL before the section mounts.
    if (!clone) unawaited(ref.read(itemImagesProvider(item.id).future));
    if (!clone && (item.primaryImageUrl?.trim().isNotEmpty ?? false)) {
      ref.read(itemImagesProvider(item.id).notifier).seed([
        seedItemImageFromUrl(item.id, item.primaryImageUrl!),
      ]);
    }

    final notifier = ref.read(addItemFormProvider.notifier);
    notifier.setInitialType(item.type);
    notifier.updateItemName(item.name);
    _itemNameController.text = item.name;

    if (item.shortName != null) {
      notifier.updateShortName(item.shortName!);
      _shortNameController.text = item.shortName!;
    }
    if (item.alias != null) {
      notifier.updateAlias(item.alias!);
      _aliasController.text = item.alias!;
    }
    if (item.searchKeywords.isNotEmpty) {
      final keywords = item.searchKeywords.join(', ');
      notifier.updateSearchKeywords(keywords);
      _searchKeywordsController.text = keywords;
    }

    if (item.hsnCode != null) {
      notifier.updateHsn(item.hsnCode!);
      _hsnController.text = item.hsnCode!;
    }
    if (!clone && item.barcode != null) {
      notifier.updateItemCode(item.barcode!);
      _itemCodeController.text = item.barcode!;
    }
    if (item.description != null) {
      notifier.updateDescription(item.description!);
      _descriptionController.text = item.description!;
    }
    if (item.salePrice != null) {
      notifier.updateSalePrice(item.salePrice!);
      _salePriceController.text = formatIndianItemPriceField(item.salePrice!);
    }
    if (item.mrp != null && item.mrp! > 0) {
      notifier.setStoredMrp(item.mrp!);
      _mrpController.text = formatIndianItemPriceInput(item.mrp!);
    }
    if (item.purchasePrice != null && item.purchasePrice! > 0) {
      notifier.updateAtPrice(item.purchasePrice!);
      _atPriceController.text = formatIndianItemPriceField(item.purchasePrice!);
    }
    if (item.mrp != null &&
        item.mrp! > 0 &&
        item.salePrice != null &&
        item.salePrice! > 0) {
      notifier.syncMrpSaleDiscountFromPrices();
    }
    _syncMrpSaleDiscountController();
    _syncSalePriceDiscountController();
    if (item.categoryId != null) notifier.setCategory(item.categoryId);
    if (item.subcategoryId != null) notifier.setSubcategory(item.subcategoryId);
    if (item.brandId != null) notifier.setBrand(item.brandId);
    if (!clone && item.primaryImageUrl != null) {
      notifier.updatePrimaryImageUrl(item.primaryImageUrl!);
      _primaryImageUrlController.text = item.primaryImageUrl!;
    }

    try {
      final service = await ref.read(inventoryServiceProvider.future);
      final detailDto = await service.fetchItemDetailDto(item.id);

      final detailLocation = detailDto.locations.firstOrNull;
      final prefetchLocationId = detailLocation?.id.trim();
      final rackPrefetchLocationId =
          prefetchLocationId != null && prefetchLocationId.isNotEmpty
          ? prefetchLocationId
          : null;

      final locationsFuture = clone
          ? Future.value(const <ItemLocationModel>[])
          : service.fetchItemLocations(item.id);
      final historyFuture = !clone && rackPrefetchLocationId != null
          ? service.fetchItemLocationHistory(rackPrefetchLocationId)
          : null;

      if (!clone && detailLocation != null && mounted) {
        _applyRackShellFromDetailLocation(detailLocation, notifier);
      }
      if (historyFuture != null) {
        unawaited(_applyPrefetchedRackHistory(historyFuture));
      }

      await ref.read(itemTierPricesProvider.notifier).ensureInitialized();

      final pricingSnapshot = ItemPricingFormCodec.readFrom(
        detailDto.customFields,
      );
      notifier.applyPricingFormSnapshot(pricingSnapshot);
      _syncPricingDiscountControllers();
      _syncMinWholesaleQtyController();
      _syncOnlineStoreControllers();
      final extras = ref.read(addItemFormProvider);
      _additionalCessController.text = extras.additionalCess > 0
          ? extras.additionalCess.toString().replaceAll(RegExp(r'\.0$'), '')
          : '';
      _onlineStoreDescriptionController.text = extras.onlineStoreDescription;

      if (detailDto.purchasePrice.isNotEmpty) {
        final purchasePrice = double.tryParse(detailDto.purchasePrice);
        if (purchasePrice != null) {
          notifier.updateAtPrice(purchasePrice);
          _atPriceController.text = formatIndianItemPriceField(purchasePrice);
        }
      }
      final detailSalePrice = double.tryParse(detailDto.salePrice);
      if (detailSalePrice != null && detailSalePrice > 0) {
        notifier.updateSalePrice(detailSalePrice);
        _salePriceController.text = formatIndianItemPriceField(detailSalePrice);
      }
      if (detailDto.mrp != null && detailDto.mrp!.isNotEmpty) {
        final mrp = double.tryParse(detailDto.mrp!);
        if (mrp != null && mrp > 0) {
          notifier.setStoredMrp(mrp);
          _mrpController.text = formatIndianItemPriceInput(mrp);
        }
      }
      if (pricingSnapshot.mrpSaleDiscount == null &&
          ref.read(addItemFormProvider).mrp > 0 &&
          ref.read(addItemFormProvider).salePrice > 0) {
        notifier.syncMrpSaleDiscountFromPrices();
      }
      _syncMrpSaleDiscountController();

      final tierMap = ref
          .read(itemTierPricesProvider.notifier)
          .tierPricesFor(item.id);
      var tiers = const <TierPriceModel>[];
      try {
        tiers = await service.fetchItemTierPrices(item.id);
      } on Object {
        // Tier prices may be unavailable offline; form still opens from local item.
      }

      final wholesaleFromTiers =
          tiers
              .where((tier) => tier.pricingTier == 'tier_2')
              .map((tier) => tier.price)
              .firstOrNull ??
          tierMap[PriceTier.wholesale];
      if (wholesaleFromTiers != null && wholesaleFromTiers > 0) {
        _applyStoredWholesalePrice(notifier, wholesaleFromTiers);
      }

      final localTiers = tierMap.isNotEmpty
          ? tierMap
          : ref.read(itemTierPricesProvider).value?[item.id];
      if (localTiers != null && localTiers.isNotEmpty) {
        final rows = localTiers.entries
            .map(
              (entry) => ItemTierPriceRow(
                id: _nextTierRowId(),
                tierKey: entry.key,
                price: entry.value,
              ),
            )
            .toList();
        notifier.setTierPrices(rows);
        final wholesale = localTiers[PriceTier.wholesale];
        if (wholesale != null && wholesale > 0) {
          _applyStoredWholesalePrice(notifier, wholesale);
        }
      } else if (wholesaleFromTiers != null && wholesaleFromTiers > 0) {
        notifier.setTierPrices([
          ItemTierPriceRow(
            id: _nextTierRowId(),
            tierKey: PriceTier.wholesale,
            price: wholesaleFromTiers,
          ),
        ]);
      }
      if (detailDto.reorderLevel != null &&
          detailDto.reorderLevel!.isNotEmpty) {
        final reorderLevel = double.tryParse(detailDto.reorderLevel!);
        if (reorderLevel != null) {
          notifier.updateMinStock(reorderLevel);
          _syncMinStockController(
            reorderLevel,
            ref.read(unitsProvider),
            quantityDecimalPlaces: ref.read(itemQuantityDecimalPlacesProvider),
          );
        }
      }

      if (detailDto.shortName != null && detailDto.shortName!.isNotEmpty) {
        notifier.updateShortName(detailDto.shortName!);
        _shortNameController.text = detailDto.shortName!;
      }
      if (detailDto.alias != null && detailDto.alias!.isNotEmpty) {
        notifier.updateAlias(detailDto.alias!);
        _aliasController.text = detailDto.alias!;
      }
      if (detailDto.searchKeywords.isNotEmpty) {
        final keywords = detailDto.searchKeywords.join(', ');
        notifier.updateSearchKeywords(keywords);
        _searchKeywordsController.text = keywords;
      }
      final defaultTax = double.tryParse(detailDto.defaultTaxRate ?? '');
      if (defaultTax != null) {
        notifier.setTaxRate(ItemTaxRate.labelForPercent(defaultTax));
      }
      if (detailDto.alternativeItemIds.isNotEmpty) {
        notifier.setAlternativeItemIds(detailDto.alternativeItemIds);
      }

      final customValues = ItemCustomFieldsCodec.decode(detailDto.customFields);
      notifier.setCustomFieldValues(customValues);
      _syncCustomFieldControllers(customValues);

      final purchaseTaxMode = ItemPricingTaxCodec.purchasePriceTaxModeFrom(
        detailDto.customFields,
      );
      if (purchaseTaxMode != null) {
        notifier.setPurchasePriceTaxMode(purchaseTaxMode);
      }
      final saleTaxMode = ItemPricingTaxCodec.salePriceTaxModeFrom(
        detailDto.customFields,
      );
      // New items default to With Tax; items saved before a sale tax mode
      // was stored were priced Without Tax, so keep that when editing them.
      if (saleTaxMode != null) {
        notifier.setSalePriceTaxMode(saleTaxMode);
      } else {
        notifier.hydrateSalePriceTaxMode(PriceTaxMode.withoutTax);
      }

      final batchMode = ItemInventoryTrackingCodec.batchModeFrom(
        detailDto.customFields,
      );
      final serialMode = ItemInventoryTrackingCodec.serialModeFrom(
        detailDto.customFields,
      );
      final openingBatches = ItemInventoryTrackingCodec.openingBatchesFrom(
        detailDto.customFields,
      );
      final openingSerials = ItemInventoryTrackingCodec.openingSerialsFrom(
        detailDto.customFields,
      );
      if (batchMode ||
          serialMode ||
          openingBatches.isNotEmpty ||
          openingSerials.isNotEmpty) {
        notifier.hydrateInventoryTracking(
          batchTrackingEnabled: batchMode,
          serialTrackingEnabled: serialMode,
          openingStockBatches: clone ? const [] : openingBatches,
          openingSerialNos: clone ? const [] : openingSerials,
        );
        if (!clone &&
            (openingBatches.isNotEmpty || openingSerials.isNotEmpty)) {
          _syncOpeningQtyController(
            openingBatches.isNotEmpty
                ? OpeningStockBatchRow.totalQty(openingBatches)
                : openingSerials.length.toDouble(),
            ref.read(unitsProvider),
            quantityDecimalPlaces: ref.read(itemQuantityDecimalPlacesProvider),
          );
        }
      }

      // Prefer detail opening summary; do not fall back to current quantity —
      // that value is stock on hand, not opening, and re-saving it fails once
      // other inventory movements exist.
      final openingQty =
          double.tryParse(detailDto.openingStock?.totalQuantity ?? '') ?? 0;
      _initialOpeningQty = clone ? 0 : openingQty;
      if (!clone && openingQty > 0) {
        notifier.updateOpeningQty(openingQty);
        _syncOpeningQtyController(
          openingQty,
          ref.read(unitsProvider),
          quantityDecimalPlaces: ref.read(itemQuantityDecimalPlacesProvider),
        );
      }

      final openingGodown = detailDto.openingStock?.godowns.firstOrNull;
      final godownId = openingGodown?.godownId ?? detailLocation?.godownId;
      if (godownId != null) {
        notifier.setGodown(godownId);
      }

      final itemLocations = await locationsFuture;
      if (itemLocations.isNotEmpty && mounted) {
        final firstLocation = itemLocations.first;
        _applyRackLocationFromApi(firstLocation);
        if (rackPrefetchLocationId != firstLocation.id &&
            _rackHistory.isEmpty) {
          await _refreshRackHistory(firstLocation.id);
        }
      } else if (rackPrefetchLocationId != null &&
          mounted &&
          _rackHistory.isEmpty) {
        await _refreshRackHistory(rackPrefetchLocationId);
      }

      final units = ref.read(inventoryUnitsProvider).value ?? [];
      final unit = units
          .where((u) => u.shortName == detailDto.baseUnit)
          .firstOrNull;
      if (unit != null) {
        notifier.setUnits(baseUnitId: unit.id);
      }
    } catch (_) {
      // Keep list-item fields if detail fetch fails.
    }

    try {
      await ref.read(itemSuppliersProvider.notifier).ensureInitialized();
      final localSuppliers = ref
          .read(itemSuppliersProvider.notifier)
          .suppliersFor(item.id);
      if (localSuppliers.isNotEmpty) {
        final formState = ref.read(addItemFormProvider);
        final parties = ref.read(partiesListProvider);
        final partiesById = {for (final party in parties) party.id: party};
        notifier.mergeSupplierParties(
          partyIds: localSuppliers,
          product: _suppliersProductSnapshot(formState),
          partiesById: partiesById,
        );
      }
    } on Object {
      // Local suppliers cache is best-effort.
    }

    try {
      final bom = await ref
          .read(itemBomProvider.notifier)
          .fetchForItem(item.id);
      notifier.setBomFromModel(bom);
    } on Object {
      // BOM cache is best-effort.
    }

    if (mounted) {
      _applyDefaultRackEmployeeIfEmpty();
      setState(() {});
    }
  }

  void _handleItemTypeChange(ItemType type) {
    final form = ref.read(addItemFormProvider);
    if (form.itemType == type) return;

    final itemSettings =
        ref.read(itemSettingsProvider).value ?? ItemSettings.defaults();
    final oldController = _tabController..removeListener(_onTabChanged);
    final newController = TabController(
      length: _visibleTabs(itemSettings, type).length,
      vsync: this,
    )..addListener(_onTabChanged);
    _tabLayoutSignature = _tabLayoutSignatureFor(itemSettings, type);

    // Update form type before swapping the controller so TabBar tabs and
    // controller length stay in sync on the next build.
    ref.read(addItemFormProvider.notifier).setItemType(type);
    ref.read(addItemFormProvider.notifier).setActiveTab(0);
    ref.read(inventoryItemsTabIndexProvider.notifier).selectForItemType(type);
    _ensureDefaultBaseUnit();

    setState(() {
      _tabController = newController;
      _tabSlideDirection = 0;
    });

    // Dispose after rebuild so TabBar stops using the old controller.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      oldController.dispose();
    });
  }

  void _onTabChanged() {
    final newIndex = _tabController.index;
    final currentTab = ref.read(addItemFormProvider).activeTab;
    if (newIndex == currentTab) return;

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _tabSlideDirection = newIndex > currentTab ? 1 : -1;
      _formDetailsExpanded = false;
    });
    ref.read(addItemFormProvider.notifier).setActiveTab(newIndex);
  }

  void _toggleUpperSectionExpanded() {
    setState(() => _formDetailsExpanded = !_formDetailsExpanded);
  }

  Future<void> _patchCalculateTaxBasedOnMrp(bool value) async {
    await ref
        .read(itemSettingsProvider.notifier)
        .patch(
          (settings) => settings.copyWith(calculateTaxBasedOnMrp: value),
          silent: true,
        );
  }

  Widget _buildMaintainedTabPanel({
    required AddItemFormState form,
    required AddItemForm notifier,
    required ItemSettings itemSettings,
    String? selectedCategory,
    required bool mobile,
  }) {
    final tabs = _visibleTabs(itemSettings, form.itemType);
    if (tabs.isEmpty) {
      return const SizedBox.shrink();
    }
    final activeIndex = form.activeTab.clamp(0, tabs.length - 1);
    return MaintainedTabSwitcher(
      activeIndex: activeIndex,
      children: [
        for (final tabId in tabs)
          mobile
              ? _buildMobileTabContent(
                  form,
                  notifier,
                  itemSettings,
                  tabId: tabId,
                )
              : _buildActiveTabContent(
                  form,
                  notifier,
                  itemSettings,
                  selectedCategory,
                  tabId: tabId,
                ),
      ],
    );
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    _itemNameController.dispose();
    _shortNameController.dispose();
    _aliasController.dispose();
    _searchKeywordsController.dispose();
    _hsnController.dispose();
    _itemCodeController.dispose();
    _descriptionController.dispose();
    _salePriceController.dispose();
    _mrpController.dispose();
    _mrpSaleDiscountController.dispose();
    _mrpWholesaleDiscountController.dispose();
    _salePriceDiscountController.dispose();
    _wholesalePriceController.dispose();
    _onlineStoreWholesalePriceController.dispose();
    _minWholesaleQtyController.dispose();
    _openingQtyController.dispose();
    _atPriceController.dispose();
    _minStockController.dispose();
    _locationController.dispose();
    _rackCapacityController.dispose();
    _rackEmployeeController.dispose();
    _onlineStorePriceController.dispose();
    _onlineStoreDescriptionController.dispose();
    _additionalCessController.dispose();
    for (final controller in _customFieldControllers) {
      controller.dispose();
    }
    _primaryImageUrlController.dispose();
    for (final controller in _rawMaterialControllers.values) {
      controller.dispose();
    }
    for (final controller in _additionalCostControllers.values) {
      controller.dispose();
    }
    for (final controller in _tierPriceControllers.values) {
      controller.dispose();
    }
    _mobileFormScrollController.dispose();
    super.dispose();
  }

  TextEditingController _rawController(String id, String initial) {
    return _rawMaterialControllers.putIfAbsent(
      id,
      () => TextEditingController(text: initial),
    );
  }

  void _syncItemNameFromController() {
    final raw = _itemNameController.text;
    final normalized = raw.isEmpty ? raw : Validators.normalizeMasterName(raw);
    if (normalized != raw) {
      _itemNameController.text = normalized;
    }
    ref
        .read(addItemFormProvider.notifier)
        .setItemNameFromController(normalized);
  }

  void _syncPricingFieldsFromControllers(AddItemForm notifier) {
    notifier.setStoredMrp(parseIndianItemPriceInput(_mrpController.text));
    notifier.updateMrpSaleDiscount(
      double.tryParse(_mrpSaleDiscountController.text.trim()) ?? 0,
    );
    notifier.updateMrpWholesaleDiscount(
      double.tryParse(_mrpWholesaleDiscountController.text.trim()) ?? 0,
    );
    notifier.updateSalePrice(
      parseIndianItemPriceInput(_salePriceController.text),
    );
    notifier.updateSalePriceDiscount(
      double.tryParse(_salePriceDiscountController.text.trim()) ?? 0,
    );
    if (_wholesalePriceController.text.trim().isNotEmpty) {
      notifier.updateWholesalePrice(
        parseIndianItemPriceInput(_wholesalePriceController.text),
      );
    }
    notifier.updateAtPrice(parseIndianItemPriceInput(_atPriceController.text));
    notifier.updateMinWholesaleQty(
      double.tryParse(_minWholesaleQtyController.text.trim()) ?? 0,
    );
  }

  Future<void> _save({required bool saveAndNew}) async {
    if (_isSaving) return;
    final notifier = ref.read(addItemFormProvider.notifier);
    _syncItemNameFromController();
    _syncPricingFieldsFromControllers(notifier);
    if (!notifier.validate()) {
      _revealFieldErrors();
      _focusPricingTabIfDiscountErrors();
      return;
    }

    final formForRack = ref.read(addItemFormProvider);
    final rackEmployeeError = validateRackShelfEmployee(
      rack: formForRack.location.trim(),
      initialRack: _initialRackLocation,
      employee: _rackEmployeeController.text.trim(),
      pendingPhoto: _pendingRackPhoto,
      locationId: _rackLocationId,
    );
    if (rackEmployeeError != null) {
      setState(() => _rackEmployeeError = rackEmployeeError);
      if (formForRack.itemType != ItemType.service) {
        ref.read(addItemFormProvider.notifier).setActiveTab(1);
        _tabController.index = 1;
      }
      showOverlaySnackBar(context, message: rackEmployeeError);
      return;
    }

    if (ref.read(isDemoExperienceProvider)) {
      await showSubscriptionRequiredDialog(
        context,
        ref: ref,
        closeHostRouteOnNavigate: widget.fullPage,
      );
      return;
    }

    if (!await _confirmDuplicateNameIfNeeded()) return;
    if (!mounted) return;

    setState(() {
      _rackEmployeeError = null;
      _isSaving = true;
    });

    try {
      final form = ref.read(addItemFormProvider);
      InventoryItem? savedItem;
      final editItem = widget.editItem;
      if (editItem != null) {
        savedItem = await ref
            .read(inventoryItemsProvider.notifier)
            .updateItemFromForm(
              editItem.id,
              form,
              initialOpeningQty: _initialOpeningQty,
            );
        await ref
            .read(itemTierPricesProvider.notifier)
            .setTierPrices(editItem.id, form.resolvedTierPriceMap);
        await ref
            .read(itemSuppliersProvider.notifier)
            .setSuppliers(
              editItem.id,
              form.supplierPartyIds,
              defaultPartyId: form.defaultSupplierPartyId,
            );
        await ref
            .read(itemBomProvider.notifier)
            .replaceFromAddItemForm(editItem.id, form);
      } else {
        savedItem = await ref
            .read(inventoryItemsProvider.notifier)
            .addItemFromForm(form);
        if (savedItem != null) {
          await ref
              .read(itemTierPricesProvider.notifier)
              .setTierPrices(savedItem.id, form.resolvedTierPriceMap);
          await ref
              .read(itemSuppliersProvider.notifier)
              .setSuppliers(
                savedItem.id,
                form.supplierPartyIds,
                defaultPartyId: form.defaultSupplierPartyId,
              );
          await ref
              .read(itemBomProvider.notifier)
              .replaceFromAddItemForm(savedItem.id, form);
          if (form.alternativeItemIds.isNotEmpty) {
            final service = await ref.read(inventoryServiceProvider.future);
            await service.replaceItemAlternatives(
              savedItem.id,
              form.alternativeItemIds,
            );
          }
        }
      }

      if (!mounted) return;

      if (savedItem != null) {
        final savedId = savedItem.id;
        setState(() => _savedItemId = savedId);
        await _syncRackShelfAfterSave(savedId, form);
        await _uploadPendingPhotosIfNeeded(savedId);
      }

      if (!mounted) return;
      setState(() => _isSaving = false);

      if (saveAndNew) {
        notifier.reset(itemType: form.itemType);
        _clearControllers();
        _initialOpeningQty = 0;
        _tabController.index = 0;
        unawaited(_applyDefaultItemTaxRate());
        return;
      }

      _popDialog(savedItem);
    } on ApiValidationException catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      final mapped = notifier.applyFieldErrors(error.fieldErrors);
      if (mapped) {
        _revealFieldErrors();
        return;
      }
      _showSaveError(InventoryErrorMapper.validationMessage(error));
    } on LicenseRequiredException catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      await presentSubscriptionRequiredForError(
        context,
        error,
        ref: ref,
        closeHostRouteOnNavigate: widget.fullPage,
      );
    } on InventoryException catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      if (await presentSubscriptionRequiredForError(context, error, ref: ref)) {
        return;
      }
      if (notifier.applyExceptionMessage(error.message)) {
        _revealFieldErrors();
        return;
      }
      _showSaveError(error.message);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      if (await presentSubscriptionRequiredForError(context, error, ref: ref)) {
        return;
      }
      _showSaveError(InventoryErrorMapper.messageForSaveItem(error));
    }
  }

  /// Duplicate item names are allowed, but the user confirms first.
  /// Returns false when the user cancels. A failed lookup never blocks saving.
  Future<bool> _confirmDuplicateNameIfNeeded() async {
    final name = ref.read(addItemFormProvider).itemName.trim();
    if (name.isEmpty) return true;
    final editItem = widget.editItem;
    if (editItem != null &&
        Validators.normalizeMasterName(editItem.name) ==
            Validators.normalizeMasterName(name)) {
      return true;
    }
    bool exists;
    try {
      final service = await ref.read(inventoryServiceProvider.future);
      exists = await service.hasActiveItemNameConflict(
        name,
        excludeItemId: editItem?.id,
      );
    } on Object {
      exists = false;
    }
    if (!exists || !mounted) return true;
    return showDuplicateItemNameConfirmation(context, itemName: name);
  }

  void _revealFieldErrors() {
    if (!_formDetailsExpanded) {
      setState(() => _formDetailsExpanded = true);
    }
    if (_isMobileFullPage && _mobileFormScrollController.hasClients) {
      unawaited(
        _mobileFormScrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  void _focusPricingTabIfDiscountErrors() {
    final form = ref.read(addItemFormProvider);
    final hasDiscountError =
        form.errorFor(ItemPricingDiscount.fieldKeyMrpSaleDiscount) != null ||
        form.errorFor(ItemPricingDiscount.fieldKeyMrpWholesaleDiscount) !=
            null ||
        form.errorFor(ItemPricingDiscount.fieldKeySalePriceDiscount) != null;
    if (!hasDiscountError) return;

    final itemSettings = ref.read(itemSettingsProvider).value;
    if (itemSettings == null) return;

    final tabs = _visibleTabs(itemSettings, form.itemType);
    final pricingIndex = tabs.indexOf(AddItemTabId.pricing);
    if (pricingIndex < 0) return;

    ref.read(addItemFormProvider.notifier).setActiveTab(pricingIndex);
    if (_tabController.index != pricingIndex) {
      _tabController.index = pricingIndex;
    }
  }

  void _showSaveError(String message) {
    if (_isMobileFullPage) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    showTransactionErrorToast(context, message: message);
  }

  void _applyRackCapacityFromShelf(
    AddItemForm notifier,
    String? shelf,
  ) {
    final capacity = RackLocationCapacity.fromShelf(shelf) ?? 0;
    notifier.updateRackCapacity(capacity);
    _syncRackCapacityController(
      capacity,
      ref.read(unitsProvider),
      quantityDecimalPlaces: ref.read(itemQuantityDecimalPlacesProvider),
    );
    _initialRackCapacity = capacity;
  }

  void _applyRackShellFromDetailLocation(
    ItemLocationSummaryDto location,
    AddItemForm notifier,
  ) {
    final rack = location.rack?.trim();
    if (rack != null && rack.isNotEmpty) {
      notifier.updateLocation(rack);
      _locationController.text = rack;
      _initialRackLocation = rack;
    }
    _applyRackCapacityFromShelf(notifier, location.shelf);
    final locationId = location.id.trim();
    if (locationId.isNotEmpty) {
      setState(() => _rackLocationId = locationId);
    }
  }

  Future<void> _applyPrefetchedRackHistory(
    Future<List<ItemLocationHistoryModel>> future,
  ) async {
    try {
      final history = await future;
      if (!mounted) return;
      setState(() => _rackHistory = history);
      warmRackHistoryThumbnails(ref.read(imageServiceProvider), history);
    } on Object {
      // History is optional UI — ignore load failures.
    }
  }

  void _applyRackLocationFromApi(ItemLocationModel firstLocation) {
    final notifier = ref.read(addItemFormProvider.notifier);
    final rackFromApi = firstLocation.rack?.trim();
    if (rackFromApi != null && rackFromApi.isNotEmpty) {
      notifier.updateLocation(rackFromApi);
      _locationController.text = rackFromApi;
      _initialRackLocation = rackFromApi;
    } else if (_locationController.text.trim().isEmpty) {
      final rackFromForm = ref.read(addItemFormProvider).location.trim();
      if (rackFromForm.isNotEmpty) {
        _locationController.text = rackFromForm;
        _initialRackLocation = rackFromForm;
      }
    }
    _applyRackCapacityFromShelf(notifier, firstLocation.shelf);
    setState(() {
      _rackLocationId = firstLocation.id;
      _rackPhotoUrl = firstLocation.photoUrl;
      _rackPhotoTakenAt = firstLocation.photoTakenAt;
      _rackLastUpdatedAt = firstLocation.updatedAt;
    });
    warmRackPhotoUrl(ref.read(imageServiceProvider), firstLocation.photoUrl);
  }

  Future<void> _refreshRackHistory(String locationId) async {
    try {
      final service = await ref.read(inventoryServiceProvider.future);
      final history = await service.fetchItemLocationHistory(locationId);
      if (!mounted) return;
      setState(() => _rackHistory = history);
      warmRackHistoryThumbnails(ref.read(imageServiceProvider), history);
    } on Object {
      // History is optional UI — ignore load failures.
    }
  }

  void _markRackShelfSyncedLocally({
    required String rack,
    required int capacity,
    String? locationId,
  }) {
    if (!mounted) return;
    setState(() {
      if (locationId != null) {
        _rackLocationId = locationId;
      }
      _initialRackLocation = rack;
      _initialRackCapacity = capacity;
    });
  }

  Future<void> _syncRackShelfAfterSave(
    String itemId,
    AddItemFormState form,
  ) async {
    final rack = form.location.trim();
    final employee = _rackEmployeeController.text.trim();
    final capacityChanged = form.rackCapacity != _initialRackCapacity;
    final hasWork =
        rackShelfHasPendingWork(
          rack: rack,
          initialRack: _initialRackLocation,
          employee: employee,
          pendingPhoto: _pendingRackPhoto,
          locationId: _rackLocationId,
        ) ||
        capacityChanged;

    if (!hasWork) return;

    final rackEmployeeError = validateRackShelfEmployee(
      rack: rack,
      initialRack: _initialRackLocation,
      employee: employee,
      pendingPhoto: _pendingRackPhotoRaw ?? _pendingRackPhoto,
      locationId: _rackLocationId,
    );
    if (rackEmployeeError != null) {
      if (!mounted) return;
      showOverlaySnackBar(context, message: rackEmployeeError);
      return;
    }

    try {
      final service = await ref.read(inventoryServiceProvider.future);
      final defaultGodown =
          form.godownId ?? (await service.getDefaultGodown())?.id;
      if (defaultGodown == null) {
        _markRackShelfSyncedLocally(rack: rack, capacity: form.rackCapacity);
        return;
      }

      // Rack label and capacity are applied via item create/update (offline-first
      // sync payload). Ensure a server location row before rack photo/history REST.
      final shelfCapacity = form.rackCapacity;
      ItemLocationModel? resolvedLocation;
      try {
        resolvedLocation = await service.ensureServerItemLocationForGodown(
          itemId: itemId,
          godownId: defaultGodown,
          rack: rack,
          rackCapacity: shelfCapacity,
        );
      } on InventoryOfflineException {
        resolvedLocation = null;
      } on Object {
        resolvedLocation = null;
      }
      var locationId = resolvedLocation?.id ?? _rackLocationId;

      if (locationId == null &&
          (_pendingRackPhotoRaw != null || _pendingRackPhoto != null)) {
        if (!mounted) return;
        showOverlaySnackBar(
          context,
          message:
              'Item saved. Rack photo will upload after sync — reopen the item '
              'and add the photo again if needed.',
        );
        _markRackShelfSyncedLocally(
          rack: rack,
          capacity: form.rackCapacity,
        );
        return;
      }

      if (_pendingRackPhotoRaw != null || _pendingRackPhoto != null) {
        if (locationId == null) return;
        final ({Uint8List bytes, String mimeType}) stamped;
        if (_pendingRackPhotoRaw != null) {
          stamped = await stampRackPhoto(
            bytes: _pendingRackPhotoRaw!,
            takenAt: DateTime.now(),
            rackShelfLabel: rack,
            employeeLabel: employee.isEmpty ? null : employee,
          );
        } else {
          stamped = (bytes: _pendingRackPhoto!, mimeType: 'image/jpeg');
        }
        final prepared = await prepareMediaUploadBytes(
          bytes: stamped.bytes,
          mimeType: stamped.mimeType,
          maxBytes: 2 * 1024 * 1024,
        );
        final upload = await service.uploadRackPhoto(
          locationId: locationId,
          bytes: prepared.bytes,
          mimeType: prepared.mimeType,
          employeeLabel: employee.isEmpty ? null : employee,
        );
        if (mounted) {
          setState(() {
            _rackLocationId = locationId;
            _rackPhotoUrl = upload.url;
            _rackPhotoTakenAt = upload.takenAt ?? DateTime.now();
            _pendingRackPhoto = null;
            _pendingRackPhotoRaw = null;
            _resetRackEmployeeToDefault();
          });
        }
        if (!mounted) return;
        await _refreshRackHistory(locationId);
      }

      if (!mounted) return;
      _markRackShelfSyncedLocally(
        rack: rack,
        capacity: form.rackCapacity,
        locationId: resolvedLocation?.id ?? locationId,
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Item saved but rack update failed: $error'),
        ),
      );
    }
  }

  Future<void> _uploadPendingPhotosIfNeeded(String itemId) async {
    if (_pendingItemPhotos.isEmpty) return;

    final remote = ref.read(itemImagesProvider(itemId)).value ?? [];
    final hasPrimary = remote.any((image) => image.isPrimary);

    try {
      final service = await ref.read(inventoryServiceProvider.future);
      for (var i = 0; i < _pendingItemPhotos.length; i++) {
        final pending = _pendingItemPhotos[i];
        final ({Uint8List bytes, String mimeType}) prepared;
        if (isItemGalleryVideoMime(pending.mimeType)) {
          prepared = (bytes: pending.bytes, mimeType: pending.mimeType);
        } else {
          prepared = await prepareMediaUploadBytes(
            bytes: pending.bytes,
            mimeType: pending.mimeType,
          );
        }
        final isPrimary = !hasPrimary && i == 0;
        await service.uploadItemImage(
          itemId,
          bytes: prepared.bytes,
          mimeType: prepared.mimeType,
          isPrimary: isPrimary,
        );
      }
      if (mounted) {
        setState(_pendingItemPhotos.clear);
      }
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Item saved but photo upload failed: $error')),
      );
    }
  }

  int _totalItemPhotoCount() {
    final editId = widget.editItem?.id;
    final remoteCount = editId != null
        ? (ref.read(itemImagesProvider(editId)).value?.length ?? 0)
        : 0;
    return remoteCount + _pendingItemPhotos.length;
  }

  Future<void> _ingestItemPhoto(PendingGalleryMedia media) async {
    final itemId = widget.editItem?.id;
    if (itemId != null && isServerBackedInventoryItemId(itemId)) {
      try {
        final ({Uint8List bytes, String mimeType}) prepared;
        if (isItemGalleryVideoMime(media.mimeType)) {
          prepared = (bytes: media.bytes, mimeType: media.mimeType);
        } else {
          prepared = await prepareMediaUploadBytes(
            bytes: media.bytes,
            mimeType: media.mimeType,
          );
        }
        final remote = ref.read(itemImagesProvider(itemId)).value ?? [];
        final isPrimary = remote.isEmpty;
        final service = await ref.read(inventoryServiceProvider.future);
        final uploaded = await service.uploadItemImage(
          itemId,
          bytes: prepared.bytes,
          mimeType: prepared.mimeType,
          isPrimary: isPrimary,
        );
        ref.read(itemImagesProvider(itemId).notifier).upsert(uploaded);
        unawaited(
          ref.read(itemImagesProvider(itemId).notifier).refreshInBackground(),
        );
        if (isPrimary) {
          ref
              .read(inventoryItemsProvider.notifier)
              .patchItemPrimaryImageUrl(itemId, uploaded.urlForGrid());
        }
        if (mounted) setState(() {});
      } on Object catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Image upload failed: $error')),
        );
      }
      return;
    }

    setState(() => _pendingItemPhotos.add(media));
  }

  void _reorderPendingItemPhoto(int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return;
    setState(() {
      ReorderableItemGalleryStrip.reorderList(
        _pendingItemPhotos,
        oldIndex,
        newIndex,
      );
    });
  }

  Future<void> _addItemPhoto() async {
    if (_totalItemPhotoCount() >= 20) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum 20 gallery files allowed')),
      );
      return;
    }

    if (AppPlatform.current.isDesktop) {
      final picked = await pickItemGalleryMediaBytes(context: context);
      if (!mounted || picked == null) return;

      if (isItemGalleryVideoMime(picked.mimeType)) {
        await _ingestItemPhoto(
          PendingGalleryMedia(bytes: picked.bytes, mimeType: picked.mimeType),
        );
        return;
      }

      final result = await showDesktopAddItemImageEditorDialog(
        context,
        initialImages: [picked.bytes],
        maxNewImages: 20 - _totalItemPhotoCount(),
      );
      if (result is ItemImageEditorSaved) {
        for (final bytes in result.images) {
          if (_totalItemPhotoCount() >= 20) break;
          await _ingestItemPhoto(
            PendingGalleryMedia(bytes: bytes, mimeType: 'image/jpeg'),
          );
        }
      }
      return;
    }

    final images = await pickItemImagesForUpload(
      context,
      existingCount: _totalItemPhotoCount(),
    );
    if (!mounted || images.isEmpty) return;

    for (final bytes in images) {
      if (_totalItemPhotoCount() >= 20) break;
      await _ingestItemPhoto(
        PendingGalleryMedia(bytes: bytes, mimeType: 'image/jpeg'),
      );
    }
  }

  Future<void> _openPendingPhoto(int index) async {
    final media = _pendingItemPhotos[index];
    if (isItemGalleryVideoMime(media.mimeType)) {
      return;
    }
    final bytes = media.bytes;
    if (AppPlatform.current.isDesktop) {
      final outcome = await cropItemImageBytes(context, imageBytes: bytes);
      if (!mounted || outcome == null) return;
      switch (outcome) {
        case ItemImageBytesCropRemoved():
          setState(() => _pendingItemPhotos.removeAt(index));
        case ItemImageBytesCropUpdated(:final bytes):
          setState(
            () => _pendingItemPhotos[index] = PendingGalleryMedia(
              bytes: bytes,
              mimeType: 'image/jpeg',
            ),
          );
      }
      return;
    }

    final outcome = await openMobileItemImagePreview(
      context,
      imageBytes: bytes,
    );
    if (!mounted || outcome == null) return;
    switch (outcome) {
      case MobileItemImagePreviewDeleted():
        setState(() => _pendingItemPhotos.removeAt(index));
      case MobileItemImagePreviewUpdated(:final bytes):
        setState(
          () => _pendingItemPhotos[index] = PendingGalleryMedia(
            bytes: bytes,
            mimeType: 'image/jpeg',
          ),
        );
    }
  }

  Future<void> _openRemotePhoto(ItemImageModel image) async {
    final itemId = widget.editItem?.id;
    if (itemId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Photo'),
        content: const Text('Remove this image from the item?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final previous = ref.read(itemImagesProvider(itemId)).value ?? [];
    ref.read(itemImagesProvider(itemId).notifier).removeLocal(image.id);

    try {
      final service = await ref.read(inventoryServiceProvider.future);
      await service.deleteItemImage(itemId, image.id);
      unawaited(
        ref.read(itemImagesProvider(itemId).notifier).refreshInBackground(),
      );
    } on Object catch (error) {
      ref.read(itemImagesProvider(itemId).notifier).applyOptimistic(previous);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete image: $error')),
      );
    }
  }

  void _clearControllers() {
    _itemNameController.clear();
    _hsnController.clear();
    _itemCodeController.clear();
    _descriptionController.clear();
    _salePriceController.clear();
    _mrpController.clear();
    _mrpSaleDiscountController.clear();
    _mrpWholesaleDiscountController.clear();
    _salePriceDiscountController.clear();
    _wholesalePriceController.clear();
    _onlineStoreWholesalePriceController.clear();
    _minWholesaleQtyController.clear();
    _openingQtyController.clear();
    _atPriceController.clear();
    _minStockController.clear();
    _locationController.clear();
    _rackCapacityController.clear();
    _resetRackEmployeeToDefault();
    _pendingRackPhoto = null;
    _pendingRackPhotoRaw = null;
    _rackEmployeeError = null;
    _rackLocationId = null;
    _savedItemId = null;
    _rackPhotoUrl = null;
    _rackLastUpdatedAt = null;
    _rackPhotoTakenAt = null;
    _rackHistory = const [];
    _initialRackLocation = '';
    _initialRackCapacity = 0;
    _onlineStorePriceController.clear();
    _onlineSameAsSale = false;
    _onlineStoreDescriptionController.clear();
    _additionalCessController.clear();
    _primaryImageUrlController.clear();
    _pendingItemPhotos.clear();
    for (final controller in _rawMaterialControllers.values) {
      controller.dispose();
    }
    for (final controller in _additionalCostControllers.values) {
      controller.dispose();
    }
    for (final controller in _tierPriceControllers.values) {
      controller.dispose();
    }
    _rawMaterialControllers.clear();
    _additionalCostControllers.clear();
    _tierPriceControllers.clear();
  }

  Future<void> _openHsnSacPicker() async {
    final form = ref.read(addItemFormProvider);
    final scope = form.itemType == ItemType.product
        ? HsnSacPickerScope.goods
        : HsnSacPickerScope.services;
    final code = await showSelectHsnSacDialog(
      context,
      scope: scope,
      initialQuery: _hsnController.text,
    );
    if (code == null || !mounted) return;
    applyPickedValueToField(_hsnController, code, context: context);
    ref.read(addItemFormProvider.notifier).updateHsn(code);
  }

  Future<void> _openUnitPicker() async {
    final form = ref.read(addItemFormProvider);
    final result = await showSelectUnitDialog(
      context,
      initialBaseUnitId: form.baseUnitId,
      initialSecondaryUnitId: form.secondaryUnitId,
    );
    if (result == null || !mounted) return;
    ref
        .read(addItemFormProvider.notifier)
        .setUnits(
          baseUnitId: result.baseUnitId,
          secondaryUnitId: result.secondaryUnitId,
        );
    final updated = ref.read(addItemFormProvider);
    final units = ref.read(unitsProvider);
    final qtyDecimals = ref.read(itemQuantityDecimalPlacesProvider);
    _syncOpeningQtyController(
      updated.openingQty,
      units,
      quantityDecimalPlaces: qtyDecimals,
    );
    _syncMinStockController(
      updated.minStock,
      units,
      quantityDecimalPlaces: qtyDecimals,
    );
    _syncRackCapacityController(
      updated.rackCapacity,
      units,
      quantityDecimalPlaces: qtyDecimals,
    );
  }

  String _displayUnitLabel() {
    final form = ref.watch(addItemFormProvider);
    final units = ref.watch(unitsProvider);
    if (form.baseUnitId == null) {
      return units.isEmpty ? 'Select unit' : 'None';
    }
    return units
            .where((unit) => unit.id == form.baseUnitId)
            .map((unit) => unit.shortName)
            .firstOrNull ??
        'None';
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(rackShelfDefaultEmployeeLabelProvider, (previous, next) {
      if (next == null || next.isEmpty) return;
      if (_rackEmployeeController.text.trim().isNotEmpty) return;
      setState(() => _rackEmployeeController.text = next);
    });

    ref.listen(inventoryUnitsProvider, (previous, next) {
      next.whenData((_) => _ensureDefaultBaseUnit());
    });

    ref.listen<int>(inventoryItemsTabIndexProvider, (previous, next) {
      if (next > inventoryServicesTabIndex) return;
      final targetType = next == inventoryProductsTabIndex
          ? ItemType.product
          : ItemType.service;
      if (ref.read(addItemFormProvider).itemType != targetType) {
        _handleItemTypeChange(targetType);
      }
    });

    final form = ref.watch(addItemFormProvider);
    final notifier = ref.read(addItemFormProvider.notifier);
    final categories = ref.watch(categoriesProvider);
    final categoryOptions = categories.map((c) => c.name).toList();
    final selectedCategory = categories
        .where((c) => c.id == form.categoryId)
        .map((c) => c.name)
        .firstOrNull;
    final brands = ref.watch(inventoryBrandsProvider).value ?? const [];
    final brandOptions = brands.map((brand) => brand.name).toList();
    final selectedBrand = brands
        .where((brand) => brand.id == form.brandId)
        .map((brand) => brand.name)
        .firstOrNull;
    final expiryOn = ref.watch(expiryTrackingEnabledProvider);
    final itemSettings =
        (ref.watch(itemSettingsProvider).value ?? ItemSettings.defaults())
            .withExpiryTracking(enabled: expiryOn);

    ref.listen(itemSettingsProvider, (previous, next) {
      final raw = next.value;
      if (raw == null) return;
      final settings = raw.withExpiryTracking(
        enabled: ref.read(expiryTrackingEnabledProvider),
      );
      final currentType = ref.read(addItemFormProvider).itemType;
      _ensureTabController(settings, currentType);
      if (!settings.vyapar.hasBatchTrackingFieldsConfigured &&
          form.batchTrackingEnabled) {
        notifier.clearBatchTracking();
        _syncOpeningQtyController(
          ref.read(addItemFormProvider).openingQty,
          ref.read(unitsProvider),
          quantityDecimalPlaces: settings.quantityDecimalPlaces,
        );
      }
      if (!settings.vyapar.serialTrackingEnabled &&
          form.serialTrackingEnabled) {
        notifier.clearSerialTracking();
      }
    });

    ref.listen<int>(itemQuantityDecimalPlacesProvider, (previous, next) {
      if (previous == next) return;
      final units = ref.read(unitsProvider);
      final currentForm = ref.read(addItemFormProvider);
      _syncOpeningQtyController(
        currentForm.openingQty,
        units,
        quantityDecimalPlaces: next,
      );
      _syncMinStockController(
        currentForm.minStock,
        units,
        quantityDecimalPlaces: next,
      );
      _syncRackCapacityController(
        currentForm.rackCapacity,
        units,
        quantityDecimalPlaces: next,
      );
    });

    final formBody = buildFormBody(
      form,
      notifier,
      categories,
      categoryOptions,
      selectedCategory,
      brands,
      brandOptions,
      selectedBrand,
      itemSettings,
    );

    if (_isMobileFullPage) {
      return _wrapWithCloseGuard(
        AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppTheme.lightSystemUi,
          child: Scaffold(
            backgroundColor: AppColors.surface,
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(form),
                  Expanded(
                    child: ColoredBox(
                      color: AppColors.background,
                      child: SingleChildScrollView(
                        controller: _mobileFormScrollController,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        child: formBody,
                      ),
                    ),
                  ),
                  _buildFooter(),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final media = MediaQuery.sizeOf(context);
    final availableWidth = media.width - 48;
    final preferredWidth = availableWidth >= _addItemDialogWidth
        ? _addItemDialogWidth
        : availableWidth.clamp(0, _addItemDialogMaxWidth);

    final dialogWidth = preferredWidth.toDouble();
    final fallbackHeight = media.height * _addItemDialogMaxHeightFactor;
    const dividerHeight = 1.0;

    return _wrapWithCloseGuard(
      LayoutBuilder(
        builder: (context, constraints) {
          // Respect [FormDialogShell] max height (insets + short windows). A
          // fixed 93% screen height overflows and clips fields instead of scrolling.
          final height = constraints.hasBoundedHeight
              ? constraints.maxHeight
              : fallbackHeight;

          return SizedBox(
            width: dialogWidth,
            height: height,
            child: Material(
              color: AppColors.surface,
              borderRadius: AppRadius.lgBorder,
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.max,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(form),
                  const Divider(height: dividerHeight, color: _cardBorder),
                  Expanded(child: formBody),
                  const Divider(height: dividerHeight, color: _cardBorder),
                  _buildFooter(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget buildFormBody(
    AddItemFormState form,
    AddItemForm notifier,
    List<InventoryCategory> categories,
    List<String> categoryOptions,
    String? selectedCategory,
    List<BrandModel> brands,
    List<String> brandOptions,
    String? selectedBrand,
    ItemSettings itemSettings,
  ) {
    _ensureTabController(itemSettings, form.itemType);
    final subcategories = ref
        .watch(subcategoriesProvider)
        .where((c) => c.parentId == form.categoryId)
        .toList();
    final selectedSubcategory = subcategories
        .where((c) => c.id == form.subcategoryId)
        .map((c) => c.name)
        .firstOrNull;
    final visibility = itemSettings.addItemVisibility;
    final showBarcodeScan =
        form.itemType == ItemType.product &&
        itemSettings.barcodeScanningEnabled;

    if (_isMobileFullPage) {
      return buildMobileFormBody(
        form,
        notifier,
        categories,
        categoryOptions,
        selectedCategory,
        brands,
        brandOptions,
        selectedBrand,
        itemSettings,
      );
    }

    return AppScrollbar(
      child: CustomScrollView(
        primary: true,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              FormSpacing.page,
              FormSpacing.section,
              FormSpacing.page,
              0,
            ),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  GeneralInformationSection(
                    itemType: form.itemType,
                    itemNameController: _itemNameController,
                    shortNameController: _shortNameController,
                    searchKeywordsController: _searchKeywordsController,
                    hsnController: _hsnController,
                    itemCodeController: _itemCodeController,
                    itemNameError: form.itemNameError,
                    itemNameErrorText: form.errorFor('name'),
                    baseUnitError: form.baseUnitError,
                    onItemNameChanged: (_) => notifier.noteItemNameEdited(),
                    onShortNameChanged: notifier.updateShortName,
                    onSearchKeywordsChanged: notifier.updateSearchKeywords,
                    onHsnChanged: notifier.updateHsn,
                    onPickHsnSac: _openHsnSacPicker,
                    onItemCodeChanged: notifier.updateItemCode,
                    onAssignCode: () {
                      notifier.assignCode();
                      _itemCodeController.text = ref
                          .read(addItemFormProvider)
                          .itemCode;
                    },
                    selectedCategoryId: form.categoryId,
                    selectedCategory: selectedCategory,
                    categories: categories,
                    onCategorySelected: notifier.setCategory,
                    selectedSubcategoryId: form.subcategoryId,
                    selectedSubcategory: selectedSubcategory,
                    subcategories: subcategories,
                    onSubcategorySelected: notifier.setSubcategory,
                    selectedBrandId: form.brandId,
                    selectedBrand: selectedBrand,
                    brands: brands,
                    onBrandSelected: notifier.setBrand,
                    unitLabel: _displayUnitLabel(),
                    onSelectUnit: _openUnitPicker,
                    detailsExpanded: _formDetailsExpanded,
                    showCategory: itemSettings.itemCategory,
                    showHsnSacCode: itemSettings.hsnSacCode,
                    onScanBarcode: showBarcodeScan ? _scanBarcode : null,
                  ),
                  AnimatedSize(
                    duration: _upperSectionCollapseDuration,
                    curve: _upperSectionCollapseCurve,
                    alignment: Alignment.topCenter,
                    clipBehavior: Clip.hardEdge,
                    child: _formDetailsExpanded
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (form.itemType == ItemType.product &&
                                  (visibility.showBatchTrackingSelector ||
                                      visibility
                                          .showSerialTrackingSelector)) ...[
                                const SizedBox(height: FormSpacing.section),
                                ItemTrackingModeSelector(
                                  showBatch:
                                      visibility.showBatchTrackingSelector,
                                  showSerial:
                                      visibility.showSerialTrackingSelector,
                                  batchEnabled: form.batchTrackingEnabled,
                                  serialEnabled: form.serialTrackingEnabled,
                                  serialLabel: visibility.serialFieldLabel,
                                  onSelected: (mode) => unawaited(
                                    _selectTrackingMode(
                                      mode,
                                      itemSettings.quantityDecimalPlaces,
                                    ),
                                  ),
                                  onClear: () => unawaited(
                                    _clearTracking(
                                      itemSettings.quantityDecimalPlaces,
                                    ),
                                  ),
                                ),
                              ],
                              ItemCustomFieldsSection(
                                settings: itemSettings,
                                controllerFor: _customFieldController,
                                onChanged: notifier.updateCustomFieldValue,
                              ),
                            ],
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  Center(
                    child: Material(
                      color: AppColors.surface,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: _buildUpperSectionCollapseHandle(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPersistentHeader(
            pinned: true,
            delegate: _AddItemPinnedTabBarDelegate(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: FormSpacing.page,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 43,
                      child: _buildTabBar(form, itemSettings),
                    ),
                    const Divider(height: 1, color: _cardBorder),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              FormSpacing.page,
              FormSpacing.section,
              FormSpacing.page,
              FormSpacing.section,
            ),
            sliver: SliverToBoxAdapter(
              child: _buildMaintainedTabPanel(
                form: form,
                notifier: notifier,
                itemSettings: itemSettings,
                selectedCategory: selectedCategory,
                mobile: false,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUpperSectionCollapseHandle() {
    return Center(
      // Highlighted (brand-tinted pill) so users notice the hidden details.
      child: IconButton(
        onPressed: _toggleUpperSectionExpanded,
        icon: AnimatedRotation(
          turns: _formDetailsExpanded ? 0.5 : 0,
          duration: _upperSectionCollapseDuration,
          curve: _upperSectionCollapseCurve,
          child: const Icon(
            Icons.expand_more,
            color: Colors.white,
            size: 24,
          ),
        ),
        tooltip: _formDetailsExpanded
            ? 'Collapse item details'
            : 'Expand item details',
        style: IconButton.styleFrom(
          backgroundColor: AppColors.primary,
          hoverColor: AppColors.primary.withValues(alpha: 0.85),
          elevation: 2,
          shadowColor: AppColors.primary.withValues(alpha: 0.5),
          shape: const StadiumBorder(),
        ),
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 44, height: 28),
      ),
    );
  }

  Widget buildMobileFormBody(
    AddItemFormState form,
    AddItemForm notifier,
    List<InventoryCategory> categories,
    List<String> categoryOptions,
    String? selectedCategory,
    List<BrandModel> brands,
    List<String> brandOptions,
    String? selectedBrand,
    ItemSettings itemSettings,
  ) {
    final showBarcodeScan =
        form.itemType == ItemType.product &&
        itemSettings.barcodeScanningEnabled;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MobileAddItemImageStrip(
          pendingPhotos: _pendingItemPhotos
              .map((media) => media.bytes)
              .toList(),
          onAddPhoto: () => unawaited(_addItemPhoto()),
          onTapPendingPhoto: (index) => unawaited(_openPendingPhoto(index)),
          itemId: widget.editItem?.id,
          seedPrimaryImageUrl: widget.editItem?.primaryImageUrl,
          onTapRemotePhoto: widget.editItem != null
              ? (image) => unawaited(_openRemotePhoto(image))
              : null,
        ),
        MobileAddItemGeneralSection(
          itemType: form.itemType,
          itemNameController: _itemNameController,
          itemCodeController: _itemCodeController,
          hsnController: _hsnController,
          itemNameError: form.itemNameError,
          itemNameErrorText: form.errorFor('name'),
          baseUnitError: form.baseUnitError,
          onItemNameChanged: (_) => notifier.noteItemNameEdited(),
          onItemCodeChanged: notifier.updateItemCode,
          onHsnChanged: notifier.updateHsn,
          onAssignCode: () {
            notifier.assignCode();
            _itemCodeController.text = ref.read(addItemFormProvider).itemCode;
          },
          onSelectUnit: _openUnitPicker,
          baseUnit: _selectedBaseUnit(),
          categoryOptions: categoryOptions,
          selectedCategory: selectedCategory,
          categories: categories,
          onCategorySelected: notifier.setCategory,
          selectedBrand: selectedBrand,
          brands: brands,
          onBrandSelected: notifier.setBrand,
          onAddManufacturingDetails: _openManufacturingSheet,
          onScanBarcode: showBarcodeScan ? _scanBarcode : null,
          showCategory: itemSettings.itemCategory,
          showHsnSacCode: itemSettings.hsnSacCode,
          showManufacturing:
              form.itemType == ItemType.product && itemSettings.manufacturing,
          selectedAlternativeItemIds: form.alternativeItemIds,
          excludeAlternativeItemId: widget.editItem?.id,
          onAlternativeItemIdsChanged: notifier.setAlternativeItemIds,
        ),
        ItemCustomFieldsSection(
          settings: itemSettings,
          controllerFor: _customFieldController,
          onChanged: notifier.updateCustomFieldValue,
          useMobileLayout: true,
        ),
        MobileAddItemTabBar(
          tabs: _mobileTabLabels(itemSettings, form.itemType),
          activeIndex: form.activeTab,
          onTabSelected: (index) {
            if (index == form.activeTab) return;
            FocusManager.instance.primaryFocus?.unfocus();
            final tabId = _tabIdAt(itemSettings, form.itemType, index);
            if (tabId == AddItemTabId.tierPricing) {
              notifier.ensureAllTierRows();
            }
            setState(() {
              _tabSlideDirection = index > form.activeTab ? 1 : -1;
            });
            _tabController.index = index;
            notifier.setActiveTab(index);
          },
        ),
        _buildMaintainedTabPanel(
          form: form,
          notifier: notifier,
          itemSettings: itemSettings,
          selectedCategory: null,
          mobile: true,
        ),
      ],
    );
  }

  void _syncSalePriceController() {
    final sale = ref.read(addItemFormProvider).salePrice;
    _salePriceController.text = formatIndianItemPriceField(sale);
  }

  void _syncMrpSaleDiscountController() {
    final discount = ref.read(addItemFormProvider).mrpSaleDiscount;
    _mrpSaleDiscountController.text =
        ItemPricingDiscount.formatDiscountForField(discount);
  }

  void _syncMrpWholesaleDiscountController() {
    final discount = ref.read(addItemFormProvider).mrpWholesaleDiscount;
    _mrpWholesaleDiscountController.text =
        ItemPricingDiscount.formatDiscountForField(discount);
  }

  void _syncWholesalePriceController() {
    final wholesale = ref.read(addItemFormProvider).wholesalePrice;
    _wholesalePriceController.text = formatIndianItemPriceInput(wholesale);
  }

  void _syncSalePriceDiscountController() {
    final discount = ref.read(addItemFormProvider).salePriceDiscount;
    _salePriceDiscountController.text =
        ItemPricingDiscount.formatDiscountForField(discount);
  }

  void _syncOnlineStoreControllers() {
    final form = ref.read(addItemFormProvider);
    _onlineStorePriceController.text = formatIndianItemPriceField(
      form.onlineStorePrice,
    );
    _onlineStoreWholesalePriceController.text = formatIndianItemPriceField(
      form.onlineStoreWholesalePrice,
    );
  }

  void _syncPricingDiscountControllers() {
    _syncMrpSaleDiscountController();
    _syncMrpWholesaleDiscountController();
    _syncSalePriceDiscountController();
  }

  void _syncMinWholesaleQtyController() {
    final qty = ref.read(addItemFormProvider).minWholesaleQty;
    if (qty <= 0) {
      _minWholesaleQtyController.clear();
      return;
    }
    _minWholesaleQtyController.text = qty == qty.roundToDouble()
        ? qty.toStringAsFixed(0)
        : qty.toString();
  }

  void _applyStoredWholesalePrice(AddItemForm notifier, double wholesale) {
    notifier.setStoredWholesalePrice(wholesale);
    notifier.enableWholesaleSection();
    _wholesalePriceController.text = formatIndianItemPriceInput(wholesale);
    final form = ref.read(addItemFormProvider);
    if (form.mrpWholesaleDiscount <= 0 && form.mrp > 0) {
      notifier.syncMrpWholesaleDiscountFromPrices();
    }
    _syncMrpWholesaleDiscountController();
  }

  Widget _buildMobilePricingSection({
    required AddItemFormState form,
    required AddItemForm notifier,
    required bool isService,
    required ItemSettings itemSettings,
  }) {
    final visibility = itemSettings.addItemVisibility;
    return MobileAddItemPricingSection(
      isService: isService,
      showMrp: visibility.showMrp,
      showMrpSaleDiscount: visibility.showMrpSaleDiscount,
      showMrpWholesaleDiscount: visibility.showMrpWholesaleDiscount,
      showCalculateTaxBasedOnMrp: visibility.showCalculateTaxBasedOnMrp,
      calculateTaxBasedOnMrp: itemSettings.calculateTaxBasedOnMrp,
      onCalculateTaxBasedOnMrpChanged: visibility.showCalculateTaxBasedOnMrp
          ? (value) => unawaited(_patchCalculateTaxBasedOnMrp(value))
          : null,
      mrpLabel: visibility.mrpLabel,
      showSalePriceDiscount: visibility.showSalePriceDiscount,
      showTaxRate: visibility.showTaxRate,
      showTaxMode: visibility.showTaxRate,
      showAdditionalCess: visibility.showAdditionalCess,
      additionalCessController: _additionalCessController,
      onAdditionalCessChanged: notifier.updateAdditionalCess,
      showPriceAmountInWords: itemSettings.showPriceAmountInWords,
      mrpAmount: form.mrp,
      salePriceAmount: form.salePrice,
      wholesalePriceAmount: form.wholesalePrice,
      purchasePriceAmount: form.atPrice,
      mrpController: _mrpController,
      onMrpChanged: (value) {
        notifier.updateMrp(value);
        _syncSalePriceController();
        _syncMrpSaleDiscountController();
        _syncWholesalePriceController();
        _syncMrpWholesaleDiscountController();
      },
      mrpSaleDiscountController: _mrpSaleDiscountController,
      mrpSaleDiscount: form.mrpSaleDiscount,
      onMrpSaleDiscountChanged: (value) {
        notifier.updateMrpSaleDiscount(value);
        _syncSalePriceController();
      },
      mrpSaleDiscountKind: form.mrpSaleDiscountKind,
      onMrpSaleDiscountKindChanged: (kind) {
        notifier.setMrpSaleDiscountKind(kind);
        _syncSalePriceController();
      },
      mrpWholesaleDiscountController: _mrpWholesaleDiscountController,
      mrpWholesaleDiscount: form.mrpWholesaleDiscount,
      onMrpWholesaleDiscountChanged: (value) {
        notifier.updateMrpWholesaleDiscount(value);
        _syncWholesalePriceController();
      },
      mrpWholesaleDiscountKind: form.mrpWholesaleDiscountKind,
      onMrpWholesaleDiscountKindChanged: (kind) {
        notifier.setMrpWholesaleDiscountKind(kind);
        _syncWholesalePriceController();
      },
      salePriceController: _salePriceController,
      salePriceTaxMode: form.salePriceTaxMode,
      onSalePriceChanged: (value) {
        notifier.updateSalePrice(value);
        _syncMrpSaleDiscountController();
        if (_onlineSameAsSale) _syncOnlinePriceFromSale(notifier);
      },
      onSalePriceTaxModeChanged: notifier.setSalePriceTaxMode,
      salePriceDiscountController: _salePriceDiscountController,
      salePriceDiscount: form.salePriceDiscount,
      onSalePriceDiscountChanged: notifier.updateSalePriceDiscount,
      salePriceDiscountKind: form.salePriceDiscountKind,
      onSalePriceDiscountKindChanged: notifier.setSalePriceDiscountKind,
      wholesalePriceController: _wholesalePriceController,
      wholesalePriceTaxMode: form.wholesalePriceTaxMode,
      onWholesalePriceChanged: (value) {
        notifier.updateWholesalePrice(value);
        _syncMrpWholesaleDiscountController();
      },
      onWholesalePriceTaxModeChanged: notifier.setWholesalePriceTaxMode,
      minWholesaleQtyController: _minWholesaleQtyController,
      onMinWholesaleQtyChanged: notifier.updateMinWholesaleQty,
      minWholesaleQtyUnitOptions: minWholesaleQtyUnitOptions(
        allUnits: ref.watch(unitsProvider),
        baseUnitId: form.baseUnitId,
        secondaryUnitId: form.secondaryUnitId,
      ),
      minWholesaleQtyUnitId: form.minWholesaleQtyUnitId,
      onMinWholesaleQtyUnitChanged: notifier.updateMinWholesaleQtyUnitId,
      baseUnitId: form.baseUnitId,
      purchasePriceController: _atPriceController,
      purchasePriceTaxMode: form.purchasePriceTaxMode,
      onPurchasePriceChanged: notifier.updateAtPrice,
      onPurchasePriceTaxModeChanged: notifier.setPurchasePriceTaxMode,
      taxRate: form.taxRate,
      onTaxRateChanged: notifier.setTaxRate,
      showWholesaleSection: form.showWholesaleSection,
      onAddWholesale: notifier.enableWholesaleSection,
      showWholesalePrice: itemSettings.wholesalePrice,
      quantityDecimalPlaces: itemSettings.quantityDecimalPlaces,
    );
  }

  /// Vyapar drops the "(with/without tax)" wording once Item-wise Tax is off.
  PriceTaxMode? _labelTaxMode(AddItemFormState form) {
    final settings =
        ref.watch(itemSettingsProvider).value ?? ItemSettings.defaults();
    return settings.itemWiseTax ? form.salePriceTaxMode : null;
  }

  Widget _buildMobileTierPricingSection({
    required AddItemFormState form,
    required AddItemForm notifier,
  }) {
    return MobileTierPricingSection(
      tierPrices: form.tierPrices,
      apiTierLabels: ref.watch(pricingTierLabelsProvider),
      priceControllerFor: _tierPriceController,
      onUpdateTierPrice: notifier.updateTierPriceRow,
      taxMode: _labelTaxMode(form),
    );
  }

  Widget _buildMobileTabContent(
    AddItemFormState form,
    AddItemForm notifier,
    ItemSettings itemSettings, {
    required AddItemTabId tabId,
  }) {
    final godowns = ref.watch(inventoryGodownsProvider).value ?? const [];
    return switch (tabId) {
      AddItemTabId.pricing => _buildMobilePricingSection(
        form: form,
        notifier: notifier,
        isService: form.itemType == ItemType.service,
        itemSettings: itemSettings,
      ),
      AddItemTabId.tierPricing => _buildMobileTierPricingSection(
        form: form,
        notifier: notifier,
      ),
      AddItemTabId.onlineStore => _buildMobileOnlineStoreSection(
        form,
        notifier,
      ),
      AddItemTabId.stock => MobileAddItemStockSection(
        purchasePriceTaxMode: form.purchasePriceTaxMode,
        openingQtyController: _openingQtyController,
        openingPriceController: _atPriceController,
        minStockController: _minStockController,
        asOfDate: form.asOfDate,
        onOpeningQtyChanged: notifier.updateOpeningQty,
        onOpeningPriceChanged: notifier.updateAtPrice,
        onMinStockChanged: notifier.updateMinStock,
        onAsOfDateSelected: notifier.setAsOfDate,
        asOfDatePickerKey: _asOfDatePickerKey,
        godowns: godowns,
        selectedGodownId: form.godownId,
        onGodownSelected: notifier.setGodown,
        stockQtyUnitOptions: minWholesaleQtyUnitOptions(
          allUnits: ref.watch(unitsProvider),
          baseUnitId: form.baseUnitId,
          secondaryUnitId: form.secondaryUnitId,
        ),
        baseUnitId: form.baseUnitId,
        secondaryUnitId: form.secondaryUnitId,
        baseToSecondaryRate: form.baseUnitId == null
            ? null
            : resolveBaseToSecondaryRate(
                units: ref.watch(unitsProvider),
                baseUnitId: form.baseUnitId!,
                secondaryUnitId: form.secondaryUnitId,
              ),
        openingQtyUnitId: form.openingQtyUnitId,
        minStockUnitId: form.minStockUnitId,
        onOpeningQtyUnitChanged: notifier.setOpeningQtyUnitId,
        onMinStockUnitChanged: notifier.setMinStockUnitId,
        quantityDecimalPlaces: itemSettings.quantityDecimalPlaces,
        rackShelfSection: _buildAddItemRackShelfSection(
          form: form,
          notifier: notifier,
          stockQtyUnitOptions: minWholesaleQtyUnitOptions(
            allUnits: ref.watch(unitsProvider),
            baseUnitId: form.baseUnitId,
            secondaryUnitId: form.secondaryUnitId,
          ),
          baseToSecondaryRate: form.baseUnitId == null
              ? null
              : resolveBaseToSecondaryRate(
                  units: ref.watch(unitsProvider),
                  baseUnitId: form.baseUnitId!,
                  secondaryUnitId: form.secondaryUnitId,
                ),
        ),
      ),
      AddItemTabId.productDescription => MobileAddItemProductDescriptionSection(
        descriptionController: _onlineStoreDescriptionController,
        onDescriptionChanged: notifier.updateOnlineStoreDescription,
      ),
      AddItemTabId.manufacturing => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: _buildManufacturingTab(form, notifier),
      ),
      AddItemTabId.alternatives => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: _buildAlternativesTab(form, notifier),
      ),
      AddItemTabId.suppliers => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: SuppliersSection(
          rows: form.supplierRows,
          product: _suppliersProductSnapshot(form),
          onPartiesSelected: (partyIds, partiesById, imageUrl) {
            notifier.mergeSupplierParties(
              partyIds: partyIds,
              product: _suppliersProductSnapshot(form),
              partiesById: partiesById,
              resolvedProductImageUrl: imageUrl,
            );
          },
          onUpdateRow: notifier.updateSupplierRow,
          onRemoveRow: notifier.removeSupplierRow,
          defaultPartyId: form.defaultSupplierPartyId,
          onDefaultChanged: notifier.setDefaultSupplierPartyId,
        ),
      ),
    };
  }

  Future<void> _scanBarcode() async {
    final barcode = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const MobileBarcodeScannerScreen(),
      ),
    );
    if (barcode == null || !mounted) return;
    _itemCodeController.text = barcode;
    ref.read(addItemFormProvider.notifier).updateItemCode(barcode);
  }

  Future<void> _openManufacturingSheet() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => const MobileItemManufacturingScreen(),
      ),
    );
  }

  Widget _buildHeader(AddItemFormState form) {
    final title = widget.editItem != null
        ? 'Edit Item'
        : widget.cloneFrom != null
        ? 'Clone Item'
        : 'Add Item';
    const titleStyle = TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    );
    final scope =
        ref.watch(itemSettingsProvider).value?.itemTypeScope ??
        ItemTypeScope.productsAndServices;
    final showToggle = scope.allowsBoth;
    final toggle = _ProductServiceToggle(
      isProduct: form.itemType == ItemType.product,
      onChanged: (isProduct) => _handleItemTypeChange(
        isProduct ? ItemType.product : ItemType.service,
      ),
    );

    if (AppPlatform.current.isMobile) {
      return MobileAddItemHeader(
        title: title,
        isProduct: form.itemType == ItemType.product,
        onBack: _requestClose,
        onSettings: () => unawaited(showMobileAddItemSettingsSheet(context)),
        showTypeToggle: showToggle,
        onProductServiceChanged: (isProduct) => _handleItemTypeChange(
          isProduct ? ItemType.product : ItemType.service,
        ),
      );
    }

    return SizedBox(
      height: _headerHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: FormSpacing.page),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      style: titleStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (showToggle) ...[const SizedBox(width: 8), toggle],
                ],
              ),
            ),
            _buildHeaderActions(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderActions() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: () => unawaited(
            showItemSettingsSidePanel(
              context: context,
              closeHostOnMoreSettings: true,
            ),
          ),
          icon: const Icon(
            Icons.settings_outlined,
            color: AppColors.textSecondary,
          ),
          tooltip: 'Item settings',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        ),
        const SizedBox(width: AppSpacing.sm),
        IconButton(
          onPressed: () => unawaited(_requestClose()),
          icon: const Icon(Icons.close, color: AppColors.textSecondary),
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        ),
      ],
    );
  }

  Widget _buildActiveTabContent(
    AddItemFormState form,
    AddItemForm notifier,
    ItemSettings itemSettings,
    String? selectedCategory, {
    required AddItemTabId tabId,
  }) {
    return switch (tabId) {
      AddItemTabId.pricing => _buildPricingTab(
        form,
        notifier,
        isService: form.itemType == ItemType.service,
        itemSettings: itemSettings,
      ),
      AddItemTabId.tierPricing => _buildTierPricingTab(
        form,
        notifier,
        itemSettings: itemSettings,
      ),
      AddItemTabId.stock => _buildStockTab(
        form,
        notifier,
        itemSettings: itemSettings,
        categoryName: selectedCategory,
      ),
      AddItemTabId.productDescription => _buildProductDescriptionTab(
        form,
        notifier,
      ),
      AddItemTabId.onlineStore => _buildOnlineStoreTab(form, notifier),
      AddItemTabId.manufacturing => _buildManufacturingTab(form, notifier),
      AddItemTabId.alternatives => _buildAlternativesTab(form, notifier),
      AddItemTabId.suppliers => _buildSuppliersTab(form, notifier),
    };
  }

  TextEditingController _tierPriceController(String id, String initial) {
    return _tierPriceControllers.putIfAbsent(
      id,
      () => TextEditingController(text: initial),
    );
  }

  Widget _buildPricingTab(
    AddItemFormState form,
    AddItemForm notifier, {
    required bool isService,
    required ItemSettings itemSettings,
  }) {
    final visibility = itemSettings.addItemVisibility;
    return PricingSection(
      isService: isService,
      showMrp: visibility.showMrp,
      showMrpSaleDiscount: visibility.showMrpSaleDiscount,
      showMrpWholesaleDiscount: visibility.showMrpWholesaleDiscount,
      showCalculateTaxBasedOnMrp: visibility.showCalculateTaxBasedOnMrp,
      calculateTaxBasedOnMrp: itemSettings.calculateTaxBasedOnMrp,
      onCalculateTaxBasedOnMrpChanged: visibility.showCalculateTaxBasedOnMrp
          ? (value) => unawaited(_patchCalculateTaxBasedOnMrp(value))
          : null,
      mrpLabel: visibility.mrpLabel,
      showSalePriceDiscount: visibility.showSalePriceDiscount,
      showTaxRate: visibility.showTaxRate,
      showTaxMode: visibility.showTaxRate,
      showAdditionalCess: visibility.showAdditionalCess,
      additionalCessController: _additionalCessController,
      onAdditionalCessChanged: notifier.updateAdditionalCess,
      wholesalePriceEnabled: itemSettings.wholesalePrice,
      showWholesaleSection: form.showWholesaleSection,
      onAddWholesale: notifier.enableWholesaleSection,
      showPriceAmountInWords: itemSettings.showPriceAmountInWords,
      mrpAmount: form.mrp,
      salePriceAmount: form.salePrice,
      wholesalePriceAmount: form.wholesalePrice,
      purchasePriceAmount: form.atPrice,
      mrpController: _mrpController,
      onMrpChanged: (value) {
        notifier.updateMrp(value);
        _syncSalePriceController();
        _syncMrpSaleDiscountController();
        _syncWholesalePriceController();
        _syncMrpWholesaleDiscountController();
      },
      mrpSaleDiscountController: _mrpSaleDiscountController,
      mrpSaleDiscount: form.mrpSaleDiscount,
      onMrpSaleDiscountChanged: (value) {
        notifier.updateMrpSaleDiscount(value);
        _syncSalePriceController();
      },
      mrpSaleDiscountKind: form.mrpSaleDiscountKind,
      onMrpSaleDiscountKindChanged: (kind) {
        notifier.setMrpSaleDiscountKind(kind);
        _syncSalePriceController();
      },
      mrpWholesaleDiscountController: _mrpWholesaleDiscountController,
      mrpWholesaleDiscount: form.mrpWholesaleDiscount,
      onMrpWholesaleDiscountChanged: (value) {
        notifier.updateMrpWholesaleDiscount(value);
        _syncWholesalePriceController();
      },
      mrpWholesaleDiscountKind: form.mrpWholesaleDiscountKind,
      onMrpWholesaleDiscountKindChanged: (kind) {
        notifier.setMrpWholesaleDiscountKind(kind);
        _syncWholesalePriceController();
      },
      salePriceController: _salePriceController,
      salePriceTaxMode: form.salePriceTaxMode,
      onSalePriceChanged: (value) {
        notifier.updateSalePrice(value);
        _syncMrpSaleDiscountController();
        if (_onlineSameAsSale) _syncOnlinePriceFromSale(notifier);
      },
      onSalePriceTaxModeChanged: notifier.setSalePriceTaxMode,
      salePriceDiscountController: _salePriceDiscountController,
      salePriceDiscount: form.salePriceDiscount,
      onSalePriceDiscountChanged: notifier.updateSalePriceDiscount,
      salePriceDiscountKind: form.salePriceDiscountKind,
      onSalePriceDiscountKindChanged: notifier.setSalePriceDiscountKind,
      wholesalePriceController: _wholesalePriceController,
      wholesalePriceTaxMode: form.wholesalePriceTaxMode,
      onWholesalePriceChanged: (value) {
        notifier.updateWholesalePrice(value);
        _syncMrpWholesaleDiscountController();
      },
      onWholesalePriceTaxModeChanged: notifier.setWholesalePriceTaxMode,
      minWholesaleQtyController: _minWholesaleQtyController,
      onMinWholesaleQtyChanged: notifier.updateMinWholesaleQty,
      minWholesaleQtyUnitOptions: minWholesaleQtyUnitOptions(
        allUnits: ref.watch(unitsProvider),
        baseUnitId: form.baseUnitId,
        secondaryUnitId: form.secondaryUnitId,
      ),
      minWholesaleQtyUnitId: form.minWholesaleQtyUnitId,
      onMinWholesaleQtyUnitChanged: notifier.updateMinWholesaleQtyUnitId,
      baseUnitId: form.baseUnitId,
      purchasePriceController: _atPriceController,
      purchasePriceTaxMode: form.purchasePriceTaxMode,
      onPurchasePriceChanged: notifier.updateAtPrice,
      onPurchasePriceTaxModeChanged: notifier.setPurchasePriceTaxMode,
      taxRate: form.taxRate,
      onTaxRateChanged: notifier.setTaxRate,
      decimalInputFormatter: ItemQuantityInput.formatter(
        itemSettings.quantityDecimalPlaces,
      ),
    );
  }

  Widget _buildTierPricingTab(
    AddItemFormState form,
    AddItemForm notifier, {
    required ItemSettings itemSettings,
  }) {
    return TierPricingSection(
      tierPrices: form.tierPrices,
      apiTierLabels: ref.watch(pricingTierLabelsProvider),
      priceControllerFor: _tierPriceController,
      onUpdateTierPrice: notifier.updateTierPriceRow,
      onRemoveTierPrice: (id) {
        _tierPriceControllers.remove(id)?.dispose();
        notifier.removeTierPriceRow(id);
      },
      onAddTierPrice: notifier.addTierPriceRow,
      taxMode: _labelTaxMode(form),
    );
  }

  void _syncOpeningQtyController(
    double baseQty,
    List<InventoryUnit> units, {
    required int quantityDecimalPlaces,
  }) {
    final form = ref.read(addItemFormProvider);
    final plain = _displayStockQtyText(
      baseQty: baseQty,
      displayUnitId: form.openingQtyUnitId,
      form: form,
      units: units,
      quantityDecimalPlaces: quantityDecimalPlaces,
    );
    if (plain.isEmpty) {
      _openingQtyController.text = '';
      return;
    }
    _openingQtyController.text =
        IndianDecimalInputFormatter.formatCleanedDecimal(plain);
  }

  void _syncMinStockController(
    double baseQty,
    List<InventoryUnit> units, {
    required int quantityDecimalPlaces,
  }) {
    final form = ref.read(addItemFormProvider);
    final plain = _displayStockQtyText(
      baseQty: baseQty,
      displayUnitId: form.minStockUnitId,
      form: form,
      units: units,
      quantityDecimalPlaces: quantityDecimalPlaces,
    );
    if (plain.isEmpty) {
      _minStockController.text = '';
      return;
    }
    _minStockController.text = IndianDecimalInputFormatter.formatCleanedDecimal(
      plain,
    );
  }

  void _syncRackCapacityController(
    int baseCapacity,
    List<InventoryUnit> units, {
    required int quantityDecimalPlaces,
  }) {
    if (baseCapacity <= 0) {
      _rackCapacityController.text = '';
      return;
    }
    final form = ref.read(addItemFormProvider);
    final plain = _displayStockQtyText(
      baseQty: baseCapacity.toDouble(),
      displayUnitId: form.rackCapacityUnitId,
      form: form,
      units: units,
      quantityDecimalPlaces: 0,
    );
    if (plain.isEmpty) {
      _rackCapacityController.text = '';
      return;
    }
    _rackCapacityController.text =
        IndianDecimalInputFormatter.formatCleanedDecimal(plain);
  }

  String _displayStockQtyText({
    required double baseQty,
    required String? displayUnitId,
    required AddItemFormState form,
    required List<InventoryUnit> units,
    required int quantityDecimalPlaces,
  }) {
    if (baseQty == 0) return '';
    final baseUnitId = form.baseUnitId;
    if (baseUnitId == null) {
      return formatItemQtyFieldValue(
        baseQty,
        decimalPlaces: quantityDecimalPlaces,
      );
    }
    final rate = resolveBaseToSecondaryRate(
      units: units,
      baseUnitId: baseUnitId,
      secondaryUnitId: form.secondaryUnitId,
    );
    final display = qtyFromBaseUnit(
      baseQty: baseQty,
      displayUnitId: displayUnitId ?? baseUnitId,
      baseUnitId: baseUnitId,
      secondaryUnitId: form.secondaryUnitId,
      baseToSecondaryRate: rate,
    );
    return formatItemQtyFieldValue(
      display,
      decimalPlaces: quantityDecimalPlaces,
    );
  }

  static const _addItemRackCapacityFormatter = IndianDecimalInputFormatter(
    maxDecimalDigits: 0,
    maxWholeDigitCount: ItemQuantityLimits.maxWholeDigits,
    maxAmount: ItemQuantityLimits.maxQuantity,
  );

  String _formatAddItemRackCapacityDisplay(double value) {
    if (value == 0) return '';
    return IndianDecimalInputFormatter.formatCleanedDecimal(
      value.round().toString(),
    );
  }

  void _onAddItemRackCapacityDisplayChanged(
    String text,
    String? displayUnitId, {
    required AddItemFormState form,
    required AddItemForm notifier,
    required double? baseToSecondaryRate,
  }) {
    final parsed = parseIndianDecimalInput(text);
    final displayQty = parsed.round();
    final baseUnitId = form.baseUnitId;
    if (baseUnitId == null) {
      notifier.updateRackCapacity(displayQty);
      return;
    }
    final baseQty = qtyInBaseUnit(
      qty: displayQty.toDouble(),
      qtyUnitId: displayUnitId ?? baseUnitId,
      baseUnitId: baseUnitId,
      secondaryUnitId: form.secondaryUnitId,
      baseToSecondaryRate: baseToSecondaryRate,
    );
    notifier.updateRackCapacity(baseQty.round());
  }

  void _onAddItemRackCapacityUnitChanged(
    String unitId, {
    required AddItemFormState form,
    required AddItemForm notifier,
    required double? baseToSecondaryRate,
  }) {
    final baseUnitId = form.baseUnitId;
    if (baseUnitId == null) return;
    final fromUnitId = form.rackCapacityUnitId ?? baseUnitId;
    final displayQty = parseIndianDecimalInput(
      _rackCapacityController.text.trim(),
    );
    final baseQty = qtyInBaseUnit(
      qty: displayQty,
      qtyUnitId: fromUnitId,
      baseUnitId: baseUnitId,
      secondaryUnitId: form.secondaryUnitId,
      baseToSecondaryRate: baseToSecondaryRate,
    );
    notifier.setRackCapacityUnitId(unitId);
    final newDisplay = qtyFromBaseUnit(
      baseQty: baseQty,
      displayUnitId: unitId,
      baseUnitId: baseUnitId,
      secondaryUnitId: form.secondaryUnitId,
      baseToSecondaryRate: baseToSecondaryRate,
    );
    _rackCapacityController.text = _formatAddItemRackCapacityDisplay(
      newDisplay,
    );
    notifier.updateRackCapacity(baseQty.round());
  }

  Widget _buildAddItemRackShelfSection({
    required AddItemFormState form,
    required AddItemForm notifier,
    required List<InventoryUnit> stockQtyUnitOptions,
    required double? baseToSecondaryRate,
  }) {
    return RackShelfSection(
      locationController: _locationController,
      employeeController: _rackEmployeeController,
      onLocationChanged: notifier.updateLocation,
      locationId: _rackLocationId,
      photoUrl: _rackPhotoUrl,
      photoTakenAt: _rackPhotoTakenAt,
      lastUpdatedAt: _rackLastUpdatedAt,
      history: _rackHistory,
      onPhotoChanged: (url, takenAt) {
        setState(() {
          _rackPhotoUrl = url;
          _rackPhotoTakenAt = url == null ? null : takenAt;
        });
      },
      onHistoryRefresh: _rackLocationId == null
          ? null
          : () => _refreshRackHistory(_rackLocationId!),
      pendingPhotoBytes: _pendingRackPhoto,
      onPendingPhotoChanged: (bytes) => setState(() {
        _pendingRackPhoto = bytes;
        if (bytes == null) _pendingRackPhotoRaw = null;
        if (bytes != null) _rackEmployeeError = null;
      }),
      pendingRawPhotoBytes: _pendingRackPhotoRaw,
      onPendingRawPhotoChanged: (bytes) =>
          setState(() => _pendingRackPhotoRaw = bytes),
      initialRackLocation: _initialRackLocation,
      employeeError: _rackEmployeeError,
      onEmployeeChanged: () {
        if (_rackEmployeeError == null) return;
        setState(() => _rackEmployeeError = null);
      },
      onRackPhotoUploaded: () {
        setState(() {
          _resetRackEmployeeToDefault();
          _initialRackLocation = _locationController.text.trim();
        });
      },
      onRackLocationSynced: (rack) {
        setState(() => _initialRackLocation = rack);
      },
      itemId: _rackShelfItemId,
      godownId: form.godownId,
      rackCapacity: form.rackCapacity,
      onServerLocationIdResolved: (id) => setState(() => _rackLocationId = id),
      rackCapacityController: _rackCapacityController,
      onRackCapacityChanged: notifier.updateRackCapacity,
      rackCapacityUnitOptions: stockQtyUnitOptions,
      baseUnitId: form.baseUnitId,
      secondaryUnitId: form.secondaryUnitId,
      baseToSecondaryRate: baseToSecondaryRate,
      rackCapacityUnitId: form.rackCapacityUnitId,
      onRackCapacityUnitSelected: (unitId) => _onAddItemRackCapacityUnitChanged(
        unitId,
        form: form,
        notifier: notifier,
        baseToSecondaryRate: baseToSecondaryRate,
      ),
      onRackCapacityDisplayChanged: (text, displayUnitId) =>
          _onAddItemRackCapacityDisplayChanged(
            text,
            displayUnitId,
            form: form,
            notifier: notifier,
            baseToSecondaryRate: baseToSecondaryRate,
          ),
      rackCapacityInputFormatter: _addItemRackCapacityFormatter,
      formatRackCapacityDisplay: _formatAddItemRackCapacityDisplay,
    );
  }

  Future<bool> _confirmTrackingLoss({
    required String title,
    required String message,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep tracking'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Turn off'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  /// Batch and serial tracking are mutually exclusive: picking one turns the
  /// other off (asking first if that would discard entered opening data).
  Future<void> _selectTrackingMode(ItemTrackingMode mode, int decimals) async {
    final form = ref.read(addItemFormProvider);
    if (mode == ItemTrackingMode.batch) {
      if (form.serialTrackingEnabled) {
        await _setSerialTracking(false, decimals);
        if (!mounted || ref.read(addItemFormProvider).serialTrackingEnabled) {
          return;
        }
      }
      await _setBatchTracking(true, decimals);
    } else {
      if (form.batchTrackingEnabled) {
        await _setBatchTracking(false, decimals);
        if (!mounted || ref.read(addItemFormProvider).batchTrackingEnabled) {
          return;
        }
      }
      await _setSerialTracking(true, decimals);
    }
  }

  Future<void> _clearTracking(int decimals) async {
    final form = ref.read(addItemFormProvider);
    if (form.batchTrackingEnabled) {
      await _setBatchTracking(false, decimals);
      if (!mounted || ref.read(addItemFormProvider).batchTrackingEnabled) {
        return;
      }
    }
    if (ref.read(addItemFormProvider).serialTrackingEnabled) {
      await _setSerialTracking(false, decimals);
    }
  }

  /// Turning batch tracking off drops the opening batch details.
  Future<void> _setBatchTracking(bool on, int decimals) async {
    final notifier = ref.read(addItemFormProvider.notifier);
    final form = ref.read(addItemFormProvider);
    if (!on && form.hasOpeningBatchData) {
      final confirmed = await _confirmTrackingLoss(
        title: 'Turn off batch tracking?',
        message:
            'The opening batch details (batch no., dates, MRP) entered for '
            'this item will be removed.',
      );
      if (!confirmed || !mounted) return;
    }
    notifier.setBatchTrackingEnabled(on);
    _syncOpeningQtyController(
      ref.read(addItemFormProvider).openingQty,
      ref.read(unitsProvider),
      quantityDecimalPlaces: decimals,
    );
  }

  Future<void> _setSerialTracking(bool on, int decimals) async {
    final notifier = ref.read(addItemFormProvider.notifier);
    final form = ref.read(addItemFormProvider);
    if (!on && form.hasOpeningSerials) {
      final confirmed = await _confirmTrackingLoss(
        title: 'Turn off serial tracking?',
        message:
            'The opening serial numbers entered for this item will be removed.',
      );
      if (!confirmed || !mounted) return;
    }
    notifier.setSerialTrackingEnabled(on);
    _syncOpeningQtyController(
      ref.read(addItemFormProvider).openingQty,
      ref.read(unitsProvider),
      quantityDecimalPlaces: decimals,
    );
  }

  Future<void> _openOpeningSerialsDialog(AddItemForm notifier) async {
    final form = ref.read(addItemFormProvider);
    final result = await showSaleItemSerialNoDialog(
      context,
      initialSerials: joinSaleItemSerialNos(form.openingSerialNos),
    );
    if (result == null || !mounted) return;
    notifier.setOpeningSerialNos(parseSaleItemSerialNos(result));
    _syncOpeningQtyController(
      ref.read(addItemFormProvider).openingQty,
      ref.read(unitsProvider),
      quantityDecimalPlaces: ref.read(itemQuantityDecimalPlacesProvider),
    );
  }

  Future<void> _openOpeningStockBatchesDialog({
    required AddItemFormState form,
    required AddItemForm notifier,
    required ItemSettings itemSettings,
    required String? categoryName,
  }) async {
    _syncItemNameFromController();
    final syncedForm = ref.read(addItemFormProvider);
    final result = await showAddOpeningStockBatchesDialog(
      context,
      itemName: syncedForm.itemName.trim().isEmpty
          ? 'Item'
          : syncedForm.itemName.trim(),
      categoryLabel: categoryName ?? '',
      vyapar: itemSettings.vyapar,
      initialRows: form.openingStockBatches,
      quantityDecimalPlaces: itemSettings.quantityDecimalPlaces,
    );
    if (result == null || !mounted) return;
    notifier.setOpeningStockBatches(result);
    _syncOpeningQtyController(
      ref.read(addItemFormProvider).openingQty,
      ref.read(unitsProvider),
      quantityDecimalPlaces: itemSettings.quantityDecimalPlaces,
    );
  }

  Widget _buildStockTab(
    AddItemFormState form,
    AddItemForm notifier, {
    required ItemSettings itemSettings,
    String? categoryName,
  }) {
    final units = ref.watch(unitsProvider);
    final stockQtyUnitOptions = minWholesaleQtyUnitOptions(
      allUnits: units,
      baseUnitId: form.baseUnitId,
      secondaryUnitId: form.secondaryUnitId,
    );
    final baseToSecondaryRate = form.baseUnitId == null
        ? null
        : resolveBaseToSecondaryRate(
            units: units,
            baseUnitId: form.baseUnitId!,
            secondaryUnitId: form.secondaryUnitId,
          );

    final stockSection = StockSection(
      purchasePriceTaxMode: form.purchasePriceTaxMode,
      openingQtyController: _openingQtyController,
      openingPriceController: _atPriceController,
      minStockController: _minStockController,
      locationController: _locationController,
      rackCapacityController: _rackCapacityController,
      onRackCapacityChanged: notifier.updateRackCapacity,
      employeeController: _rackEmployeeController,
      asOfDate: form.asOfDate,
      onOpeningQtyChanged: notifier.updateOpeningQty,
      onOpeningPriceChanged: notifier.updateAtPrice,
      onMinStockChanged: notifier.updateMinStock,
      onLocationChanged: notifier.updateLocation,
      onAsOfDateSelected: notifier.setAsOfDate,
      asOfDatePickerKey: _asOfDatePickerKey,
      stockQtyUnitOptions: stockQtyUnitOptions,
      baseUnitId: form.baseUnitId,
      secondaryUnitId: form.secondaryUnitId,
      baseToSecondaryRate: baseToSecondaryRate,
      openingQtyUnitId: form.openingQtyUnitId,
      minStockUnitId: form.minStockUnitId,
      onOpeningQtyUnitChanged: notifier.setOpeningQtyUnitId,
      onMinStockUnitChanged: notifier.setMinStockUnitId,
      rackCapacityUnitId: form.rackCapacityUnitId,
      onRackCapacityUnitChanged: notifier.setRackCapacityUnitId,
      rackLocationId: _rackLocationId,
      rackPhotoUrl: _rackPhotoUrl,
      rackPhotoTakenAt: _rackPhotoTakenAt,
      rackLastUpdatedAt: _rackLastUpdatedAt,
      rackHistory: _rackHistory,
      onRackPhotoChanged: (url, takenAt) {
        setState(() {
          _rackPhotoUrl = url;
          _rackPhotoTakenAt = url == null ? null : takenAt;
        });
      },
      onRackHistoryRefresh: _rackLocationId == null
          ? null
          : () => _refreshRackHistory(_rackLocationId!),
      pendingRackPhotoBytes: _pendingRackPhoto,
      onPendingRackPhotoChanged: (bytes) => setState(() {
        _pendingRackPhoto = bytes;
        if (bytes == null) _pendingRackPhotoRaw = null;
        if (bytes != null) _rackEmployeeError = null;
      }),
      pendingRackPhotoRawBytes: _pendingRackPhotoRaw,
      onPendingRackPhotoRawChanged: (bytes) =>
          setState(() => _pendingRackPhotoRaw = bytes),
      initialRackLocation: _initialRackLocation,
      rackEmployeeError: _rackEmployeeError,
      onRackEmployeeChanged: () {
        if (_rackEmployeeError == null) return;
        setState(() => _rackEmployeeError = null);
      },
      onRackPhotoUploaded: () {
        setState(() {
          _resetRackEmployeeToDefault();
          _initialRackLocation = _locationController.text.trim();
        });
      },
      onRackLocationSynced: (rack) {
        setState(() => _initialRackLocation = rack);
      },
      itemId: _rackShelfItemId,
      godownId: form.godownId,
      rackCapacity: form.rackCapacity,
      onServerLocationIdResolved: (id) => setState(() => _rackLocationId = id),
      quantityDecimalPlaces: itemSettings.quantityDecimalPlaces,
      showOpeningBatchButton:
          form.batchTrackingEnabled &&
          itemSettings.vyapar.hasBatchTrackingFieldsConfigured,
      onOpeningBatchTap: () => unawaited(
        _openOpeningStockBatchesDialog(
          form: form,
          notifier: notifier,
          itemSettings: itemSettings,
          categoryName: categoryName,
        ),
      ),
      showOpeningSerialButton: form.serialTrackingEnabled,
      openingSerialCount: form.openingSerialNos.length,
      onOpeningSerialTap: () => unawaited(_openOpeningSerialsDialog(notifier)),
    );

    return stockSection;
  }

  Widget _buildProductDescriptionTab(
    AddItemFormState form,
    AddItemForm notifier,
  ) {
    return ProductDescriptionSection(
      descriptionController: _onlineStoreDescriptionController,
      onDescriptionChanged: notifier.updateOnlineStoreDescription,
      imagesSection: AddItemProductImagesSection(
        itemType: form.itemType,
        itemId: widget.editItem?.id,
        seedPrimaryImageUrl: widget.editItem?.primaryImageUrl,
        pendingPhotos: _pendingItemPhotos,
        onAddPhotos: () => unawaited(_addItemPhoto()),
        onPendingPhotoTap: (index) => unawaited(_openPendingPhoto(index)),
        onReorderPendingPhoto: _reorderPendingItemPhoto,
      ),
    );
  }

  Widget _buildMobileOnlineStoreSection(
    AddItemFormState form,
    AddItemForm notifier,
  ) {
    return MobileAddItemOnlineStoreSection(
      taxMode: _labelTaxMode(form),
      itemType: form.itemType,
      priceController: _onlineStorePriceController,
      onPriceChanged: notifier.updateOnlineStorePrice,
      descriptionController: form.itemType == ItemType.service
          ? _onlineStoreDescriptionController
          : null,
      onDescriptionChanged: form.itemType == ItemType.service
          ? notifier.updateOnlineStoreDescription
          : null,
    );
  }

  Widget _buildOnlineStoreTab(AddItemFormState form, AddItemForm notifier) {
    return OnlineStoreSection(
      taxMode: _labelTaxMode(form),
      itemType: form.itemType,
      priceController: _onlineStorePriceController,
      onPriceChanged: notifier.updateOnlineStorePrice,
      sameAsSalePrice: _onlineSameAsSale,
      onSameAsSalePriceChanged: (checked) {
        setState(() => _onlineSameAsSale = checked);
        if (checked) _syncOnlinePriceFromSale(notifier);
      },
      showSameAsSalePrice: form.salePrice > 0,
      variableTierPricing: form.onlineStoreVariableTier,
      onVariableTierPricingChanged: form.itemType == ItemType.product
          ? notifier.setOnlineStoreVariableTier
          : null,
      priceAmount: form.onlineStorePrice,
      wholesalePriceController: _onlineStoreWholesalePriceController,
      onWholesalePriceChanged: notifier.updateOnlineStoreWholesalePrice,
      wholesalePriceAmount: form.onlineStoreWholesalePrice,
      descriptionController: form.itemType == ItemType.service
          ? _onlineStoreDescriptionController
          : null,
      onDescriptionChanged: form.itemType == ItemType.service
          ? notifier.updateOnlineStoreDescription
          : null,
    );
  }

  void _syncOnlinePriceFromSale(AddItemForm notifier) {
    _onlineStorePriceController.text = _salePriceController.text;
    notifier.updateOnlineStorePrice(
      parseIndianItemPriceInput(_salePriceController.text),
    );
  }

  Widget _buildManufacturingTab(
    AddItemFormState form,
    AddItemForm notifier,
  ) {
    return ManufacturingSection(
      form: form,
      rawControllerFor: _rawController,
      onUpdateRawMaterial: notifier.updateRawMaterial,
      onSelectRawMaterialItem: notifier.selectRawMaterialItem,
      onRemoveRawMaterial: notifier.removeRawMaterialRow,
      onAddRawMaterial: notifier.addRawMaterialRow,
      onAddAdditionalCost: notifier.addAdditionalCost,
      onUpdateAdditionalCost: notifier.updateAdditionalCost,
      onRemoveAdditionalCost: notifier.removeAdditionalCost,
      additionalCostControllers: _additionalCostControllers,
    );
  }

  Widget _buildAlternativesTab(
    AddItemFormState form,
    AddItemForm notifier,
  ) {
    if (widget.editItem != null) {
      return AlternativesSection(itemId: widget.editItem!.id);
    }
    return AlternativesSection(
      draftAlternativeItemIds: form.alternativeItemIds,
      onDraftAlternativeItemIdsChanged: notifier.setAlternativeItemIds,
    );
  }

  SuppliersProductSnapshot _suppliersProductSnapshot(AddItemFormState form) {
    final brands = ref.watch(inventoryBrandsProvider).value ?? const [];
    final brandName = brands
        .where((brand) => brand.id == form.brandId)
        .map((brand) => brand.name)
        .firstOrNull;

    return SuppliersProductSnapshot(
      itemId: widget.editItem?.id,
      productImageUrl: form.primaryImageUrl,
      brandName: brandName ?? '',
      mrp: form.mrp,
      pricing: form.atPrice,
      minOrderQuantity: form.minWholesaleQty,
      productNotes: form.description,
    );
  }

  Widget _buildSuppliersTab(AddItemFormState form, AddItemForm notifier) {
    return SuppliersSection(
      rows: form.supplierRows,
      product: _suppliersProductSnapshot(form),
      onPartiesSelected: (partyIds, partiesById, imageUrl) {
        notifier.mergeSupplierParties(
          partyIds: partyIds,
          product: _suppliersProductSnapshot(form),
          partiesById: partiesById,
          resolvedProductImageUrl: imageUrl,
        );
      },
      onUpdateRow: notifier.updateSupplierRow,
      onRemoveRow: notifier.removeSupplierRow,
      defaultPartyId: form.defaultSupplierPartyId,
      onDefaultChanged: notifier.setDefaultSupplierPartyId,
    );
  }

  Widget _buildTabBar(AddItemFormState form, ItemSettings itemSettings) {
    final tabs = _visibleTabs(itemSettings, form.itemType);

    return TabBar(
      // Distinct from tab-content key — never ValueKey(itemType) alone.
      key: ValueKey(
        'add-item-tab-bar-${form.itemType.name}-${tabs.map((t) => t.name).join('-')}',
      ),
      controller: _tabController,
      // Fixed (not scrollable) so the tabs spread equally across the width.
      isScrollable: false,
      dividerHeight: 0,
      dividerColor: Colors.transparent,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      labelColor: _tabActiveColor,
      unselectedLabelColor: AppColors.textSecondary,
      indicatorColor: _tabActiveColor,
      indicatorSize: TabBarIndicatorSize.label,
      labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      unselectedLabelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
      tabs: [
        for (final tab in tabs)
          Tab(
            height: 40,
            text: tab.label,
          ),
      ],
    );
  }

  Widget _buildFooter() {
    if (_isMobileFullPage) {
      return MobileAddItemFooter(
        isSaving: _isSaving,
        onCancel: _requestClose,
        onSave: () => _save(saveAndNew: false),
      );
    }

    final footer = SizedBox(
      height: FormSpacing.footerHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: FormSpacing.page),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 360;
            final saveAndNew = OutlinedButton(
              onPressed: _isSaving ? null : () => _save(saveAndNew: true),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                side: const BorderSide(color: _cardBorder),
                minimumSize: Size(
                  compact ? double.infinity : 0,
                  FormSpacing.inputHeight,
                ),
                padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 20),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child: const Text(
                'Save & New',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            );
            final save = FilledButton(
              onPressed: _isSaving ? null : () => _save(saveAndNew: false),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: Size(
                  compact ? double.infinity : 0,
                  FormSpacing.inputHeight,
                ),
                padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 28),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child: const Text(
                'Save',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            );

            if (compact) {
              return Row(
                children: [
                  Expanded(child: saveAndNew),
                  const SizedBox(width: 12),
                  Expanded(child: save),
                ],
              );
            }

            return Row(
              children: [
                const Spacer(),
                saveAndNew,
                const SizedBox(width: 12),
                save,
              ],
            );
          },
        ),
      ),
    );

    return footer;
  }
}

class _AddItemPinnedTabBarDelegate extends SliverPersistentHeaderDelegate {
  _AddItemPinnedTabBarDelegate({required this.child});

  final Widget child;

  @override
  double get minExtent => _desktopPinnedTabBarExtent;

  @override
  double get maxExtent => _desktopPinnedTabBarExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ColoredBox(
      color: AppColors.surface,
      child: SizedBox(height: maxExtent, child: child),
    );
  }

  @override
  bool shouldRebuild(covariant _AddItemPinnedTabBarDelegate oldDelegate) {
    return child != oldDelegate.child;
  }
}

class _ProductServiceToggle extends StatelessWidget {
  const _ProductServiceToggle({
    required this.isProduct,
    required this.onChanged,
  });

  final bool isProduct;
  final ValueChanged<bool> onChanged;

  static const _trackWidth = 44.0;
  static const _trackHeight = 24.0;
  static const _thumbSize = 20.0;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () => onChanged(true),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Text(
              'Product',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isProduct ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => onChanged(!isProduct),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            width: _trackWidth,
            height: _trackHeight,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(_trackHeight / 2),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              alignment: isProduct
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              child: Container(
                width: _thumbSize,
                height: _thumbSize,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => onChanged(false),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Text(
              'Service',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: !isProduct ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
