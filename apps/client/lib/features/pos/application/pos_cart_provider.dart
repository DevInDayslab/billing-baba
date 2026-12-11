import 'dart:async';

import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/providers/data_refresh.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/inventory/application/inventory_categories_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/application/item_tier_prices_provider.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/pos/application/pos_return_cart_sync.dart';
import 'package:billing_baba/features/pos/application/pos_tax_calculator.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/settings/application/gst_tax_settings_provider.dart';
import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/application/pos_cart_clipboard.dart';
import 'package:billing_baba/features/pos/application/pos_catalog.dart';
import 'package:billing_baba/features/pos/application/pos_repository_provider.dart';
import 'package:billing_baba/features/pos/data/pos_local_data_source.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/cart_line_additional_information.dart';
import 'package:billing_baba/features/pos/models/held_bill.dart';
import 'package:billing_baba/features/pos/models/payment_entry.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:billing_baba/features/pos/models/pos_sale.dart';
import 'package:billing_baba/features/parties/utils/walk_in_party.dart';
import 'package:billing_baba/features/pos/pos_exceptions.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/item_name_autocomplete_field.dart';
import 'package:billing_baba/features/sales/utils/sale_mrp_pricing.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'pos_cart_provider.g.dart';

/// Default cart session for the POS module; sale screen uses per-tab session keys.
const defaultPosCartSessionKey = 'default';

@Riverpod(keepAlive: true)
class PosCart extends _$PosCart {
  PosLocalDataSource get _localDataSource =>
      PosLocalDataSource(ref.read(appDatabaseProvider));

  void _scheduleLoadHeldBills() {
    unawaited(
      Future(() {
        if (!ref.mounted) return;
        unawaited(_loadHeldBills());
      }),
    );
  }

  void _scheduleResetForBusinessChange() {
    unawaited(
      Future(() {
        if (!ref.mounted) return;
        state = _withTaxContext(_freshDocumentHeaderFields(const PosCartState()));
        unawaited(_loadHeldBills());
      }),
    );
  }

  static PosCartState _freshDocumentHeaderFields(PosCartState base) {
    final now = DateTime.now();
    return base.copyWith(
      invoiceNumber: 'Auto',
      invoiceNumberMode: InvoiceNumberMode.auto,
      documentDate: DateTime(now.year, now.month, now.day),
      clearInvoiceTime: true,
    );
  }

  @override
  PosCartState build({String sessionKey = defaultPosCartSessionKey}) {
    ref.listen(currentBusinessProvider, (previous, next) {
      final previousId = previous?.id;
      final nextId = next?.id;
      if (previousId != nextId) {
        _scheduleResetForBusinessChange();
      }
    });
    ref.listen(gstAllowsTransactionTaxesProvider, (previous, next) {
      if (previous == next) return;
      state = state.copyWith(gstEnabled: next);
      _syncSinglePaymentAmount();
    });
    // Defer so we never mutate state while the widget tree is building.
    _scheduleLoadHeldBills();
    return _withTaxContext(_freshDocumentHeaderFields(const PosCartState()));
  }

  /// Applies the GST setting and inter-state supply for the cart's customer.
  PosCartState _withTaxContext(PosCartState base) {
    final businessState = ref.read(currentBusinessProvider)?.state;
    return base.copyWith(
      gstEnabled: ref.read(gstAllowsTransactionTaxesProvider),
      isInterState: isPosSaleInterState(
        businessState: businessState,
        partyId: base.partyId,
        parties: ref.read(partiesListProvider),
      ),
    );
  }

  String? get _businessId => ref.read(currentBusinessProvider)?.id;

  PosItem? _livePosItem(PosItem item) {
    final inventoryItems = ref.read(inventoryItemListProvider);
    if (inventoryItems.isEmpty) return item;
    final categories = ref.read(inventoryCategoriesProvider).value ?? const [];
    return findLivePosItem(
          itemId: item.id,
          inventoryItems: inventoryItems,
          categoryNamesById: categoryNamesById(categories),
        ) ??
        item;
  }

  CartItem _applyWholesaleQtyPricing(CartItem cartItem, int quantity) {
    final live = _livePosItem(cartItem.item) ?? cartItem.item;
    final inventory = ref
        .read(inventoryItemListProvider)
        .where((item) => item.id == live.id)
        .firstOrNull;

    if (inventory == null) {
      return cartItem.copyWith(item: live, quantity: quantity);
    }

    final itemSettings =
        ref.read(itemSettingsProvider).value ?? ItemSettings.defaults();
    final wholesaleEnabled = itemSettings.wholesalePrice;
    final tierPrices =
        ref.read(itemTierPricesProvider).value?[live.id] ?? const {};
    final catalog = saleItemOptionFromInventory(
      inventory,
      tierPrices: tierPrices,
    );

    final unitPrice = resolveCatalogLineUnitPrice(
      catalog: catalog,
      batchNo: '',
      calculateSalePriceFromMrpDisc:
          itemSettings.vyapar.mrpEnabled &&
          itemSettings.vyapar.calculateSalePriceFromMrpDisc,
      useMrpForBatchTracking:
          itemSettings.vyapar.mrpEnabled &&
          itemSettings.vyapar.useMrpForBatchTracking,
      itemWholesaleSettingEnabled: wholesaleEnabled,
      invoiceWholesaleToggle: false,
      partyPriceTier: null,
      qty: quantity.toDouble(),
    );

    final override = (unitPrice - live.price).abs() > 0.0001 ? unitPrice : null;

    return cartItem.copyWith(
      item: live,
      quantity: quantity,
      unitPriceOverride: override,
    );
  }

  bool _canAddQuantity(
    PosItem item,
    int targetTotalQty, {
    bool allowInsufficientStock = false,
  }) {
    if (allowInsufficientStock) return true;
    final live = _livePosItem(item);
    if (live == null || live.stock <= 0) return false;
    return targetTotalQty <= live.stock;
  }

  PosItem resolveLiveItem(PosItem item) => _livePosItem(item) ?? item;

  int cartQuantityFor(String itemId) =>
      state.items
          .where((c) => c.item.id == itemId)
          .map((c) => c.quantity)
          .firstOrNull ??
      0;

  bool isBlockedFromAddingOne(PosItem item) {
    final live = resolveLiveItem(item);
    final existing = state.items.where((c) => c.item.id == live.id).firstOrNull;
    final allowStock = existing?.allowInsufficientStock ?? false;
    final nextQty = (existing?.quantity ?? 0) + 1;
    return !_canAddQuantity(
      live,
      nextQty,
      allowInsufficientStock: allowStock,
    );
  }

  bool isBlockedQuantity(String itemId, int targetQty) {
    final cartItem = state.items.where((c) => c.item.id == itemId).firstOrNull;
    if (cartItem == null) return false;
    return !_canAddQuantity(
      cartItem.item,
      targetQty,
      allowInsufficientStock: cartItem.allowInsufficientStock,
    );
  }

  Future<void> _loadHeldBills() async {
    final businessId = _businessId;
    if (businessId == null || businessId.isEmpty) {
      state = state.copyWith(heldBills: const []);
      return;
    }
    final bills = await _localDataSource.getHeldBills(businessId);
    state = state.copyWith(heldBills: bills);
  }

  /// Reload held bills from local storage (e.g. after resume/discard on another tab).
  Future<void> refreshHeldBills() => _loadHeldBills();

  void addItem(PosItem item, {bool allowInsufficientStock = false}) {
    final live = _livePosItem(item) ?? item;
    final index = state.items.indexWhere((c) => c.item.id == live.id);
    final existing = index >= 0 ? state.items[index] : null;
    final allowStock =
        allowInsufficientStock || (existing?.allowInsufficientStock ?? false);
    final nextQty = (existing?.quantity ?? 0) + 1;
    if (!_canAddQuantity(
      live,
      nextQty,
      allowInsufficientStock: allowStock,
    )) {
      return;
    }

    if (index >= 0) {
      final updated = List<CartItem>.from(state.items);
      updated[index] = _applyWholesaleQtyPricing(
        updated[index].copyWith(
          item: live,
          allowInsufficientStock: allowStock,
        ),
        nextQty,
      );
      state = state.copyWith(items: updated);
    } else {
      final line = _applyWholesaleQtyPricing(
        CartItem(
          item: live,
          quantity: 1,
          allowInsufficientStock: allowInsufficientStock,
        ),
        1,
      );
      state = state.copyWith(items: [...state.items, line]);
    }
    _syncSinglePaymentAmount();
  }

  void removeItem(String itemId) {
    state = state.copyWith(
      items: state.items.where((c) => c.item.id != itemId).toList(),
    );
    _syncSinglePaymentAmount();
  }

  /// Swaps a cart line's product while keeping qty, discount, and stock flags.
  ///
  /// If [newItem] is already in the cart on another line, the replaced line's
  /// quantity is merged into that line instead of creating a duplicate row.
  void replaceLineItem(String oldItemId, PosItem newItem) {
    final index = state.items.indexWhere((c) => c.item.id == oldItemId);
    if (index < 0) return;

    final existing = state.items[index];
    final live = _livePosItem(newItem) ?? newItem;
    if (live.id == oldItemId) return;

    final targetIndex = state.items.indexWhere((c) => c.item.id == live.id);
    if (targetIndex >= 0) {
      final target = state.items[targetIndex];
      final merged = _applyWholesaleQtyPricing(
        target.copyWith(
          item: live,
          allowInsufficientStock:
              target.allowInsufficientStock || existing.allowInsufficientStock,
        ),
        target.quantity + existing.quantity,
      );
      final updated = List<CartItem>.from(state.items);
      updated[targetIndex] = merged;
      updated.removeAt(index);
      state = state.copyWith(items: updated);
      _syncSinglePaymentAmount();
      return;
    }

    final updated = List<CartItem>.from(state.items);
    updated[index] = CartItem(
      item: live,
      quantity: existing.quantity,
      discountPercent: existing.discountPercent,
      allowInsufficientStock: existing.allowInsufficientStock,
    );
    state = state.copyWith(items: updated);
    _syncSinglePaymentAmount();
  }

  void updateQuantity(
    String itemId,
    int qty, {
    bool allowInsufficientStock = false,
  }) {
    if (qty <= 0) {
      removeItem(itemId);
      return;
    }

    final cartItem = state.items.where((c) => c.item.id == itemId).firstOrNull;
    if (cartItem == null) return;

    final allowStock =
        allowInsufficientStock || cartItem.allowInsufficientStock;
    var nextQty = qty;
    if (!allowStock &&
        !_canAddQuantity(
          cartItem.item,
          nextQty,
          allowInsufficientStock: false,
        )) {
      final live = _livePosItem(cartItem.item);
      nextQty = live?.stock ?? cartItem.item.stock;
      if (nextQty <= 0) {
        removeItem(itemId);
        return;
      }
    }

    final updated = state.items.map((c) {
      if (c.item.id == itemId) {
        final live = _livePosItem(c.item) ?? c.item;
        return _applyWholesaleQtyPricing(
          c.copyWith(item: live, allowInsufficientStock: allowStock),
          nextQty,
        );
      }
      return c;
    }).toList();
    state = state.copyWith(items: updated);
    _syncSinglePaymentAmount();
  }

  void updateUnitPrice(String itemId, double price) {
    if (price < 0) return;

    final updated = state.items.map((c) {
      if (c.item.id != itemId) return c;
      final catalogPrice = _livePosItem(c.item)?.price ?? c.item.price;
      final matchesCatalog = (price - catalogPrice).abs() < 0.0001;
      if (matchesCatalog) {
        return c.copyWith(discountPercent: 0, clearUnitPriceOverride: true);
      }
      return c.copyWith(discountPercent: 0, unitPriceOverride: price);
    }).toList();
    state = state.copyWith(items: updated);
    _syncSinglePaymentAmount();
  }

  void updateDiscount(String itemId, double percent) {
    final updated = state.items.map((c) {
      if (c.item.id == itemId) {
        return c.copyWith(discountPercent: percent);
      }
      return c;
    }).toList();
    state = state.copyWith(items: updated);
    _syncSinglePaymentAmount();
  }

  /// Applies line discounts by updating each line's rate (0–100 per item).
  void applyLineDiscountPercents(Map<String, double> itemIdToPercent) {
    if (itemIdToPercent.isEmpty) return;
    final updated = state.items.map((c) {
      final percent = itemIdToPercent[c.item.id];
      if (percent == null) return c;
      final clamped = percent.clamp(0, 100).toDouble();
      if (clamped <= 0) {
        return c.copyWith(discountPercent: 0, clearUnitPriceOverride: true);
      }
      final newRate = c.unitPriceForLineDiscountPercent(clamped);
      final catalogPrice = _livePosItem(c.item)?.price ?? c.item.price;
      final matchesCatalog = (newRate - catalogPrice).abs() < 0.0001;
      if (matchesCatalog) {
        return c.copyWith(discountPercent: 0, clearUnitPriceOverride: true);
      }
      return c.copyWith(discountPercent: 0, unitPriceOverride: newRate);
    }).toList();
    state = state.copyWith(items: updated);
    _syncSinglePaymentAmount();
  }

  void applyLineAdditionalInformation(
    Map<String, List<String>> itemIdToFields,
  ) {
    if (itemIdToFields.isEmpty) return;
    final updated = state.items.map((c) {
      final fields = itemIdToFields[c.item.id];
      if (fields == null) return c;
      return c.copyWith(
        additionalInformationFields: normalizeCartLineAdditionalFields(
          fields: fields,
        ),
      );
    }).toList();
    state = state.copyWith(items: updated);
  }

  void addPayment(PaymentEntry entry) {
    state = state.copyWith(payments: [...state.payments, entry]);
  }

  void removePayment(int index) {
    if (index < 0 || index >= state.payments.length) return;
    final updated = List<PaymentEntry>.from(state.payments)..removeAt(index);
    state = state.copyWith(payments: updated);
  }

  void removePaymentByMode(PaymentMode mode) {
    state = state.copyWith(
      payments: state.payments.where((p) => p.mode != mode).toList(),
    );
  }

  void updatePaymentAmount(PaymentMode mode, double amount) {
    final index = state.payments.indexWhere((payment) => payment.mode == mode);
    if (index < 0) return;

    final updated = applySplitPaymentCascade(
      payments: state.payments,
      editedIndex: index,
      amount: amount,
      totalPayable: state.totalPayable,
    );
    state = state.copyWith(payments: updated);
  }

  void updatePaymentBankAccount(PaymentMode mode, String? bankAccountId) {
    final index = state.payments.indexWhere((payment) => payment.mode == mode);
    if (index < 0) return;
    final updated = [...state.payments];
    updated[index] = updated[index].copyWith(bankAccountId: bankAccountId);
    state = state.copyWith(payments: updated);
  }

  void togglePaymentMode(PaymentMode mode) {
    final exists = state.payments.any((p) => p.mode == mode);
    if (exists) {
      removePaymentByMode(mode);
      return;
    }

    final newPayments = [
      ...state.payments,
      PaymentEntry(mode: mode, amount: 0),
    ];
    state = state.copyWith(payments: newPayments);

    if (newPayments.length == 1) {
      _syncSinglePaymentAmount();
    }
  }

  bool isPaymentModeSelected(PaymentMode mode) {
    return state.payments.any((p) => p.mode == mode);
  }

  void clearPayments() {
    state = state.copyWith(payments: []);
  }

  Future<void> holdBill() async {
    if (state.items.isEmpty) return;
    final businessId = _businessId;
    if (businessId == null || businessId.isEmpty) return;

    final bill = HeldBill(
      id: 'HOLD-${DateTime.now().millisecondsSinceEpoch}',
      items: List<CartItem>.from(state.items),
      heldAt: DateTime.now(),
      payments: List<PaymentEntry>.from(state.payments),
      customerName: state.customerName,
      orderType: state.orderType,
      partyId: state.partyId,
    );
    await _localDataSource.saveHeldBill(businessId, bill);
    state = state.copyWith(
      heldBills: [...state.heldBills, bill],
      items: [],
      payments: [],
      billDiscountPercent: 0,
      billDiscountFixedAmount: 0,
      clearCustomerName: true,
      invoiceNumber: 'Auto',
      invoiceNumberMode: InvoiceNumberMode.auto,
    );
    _refreshDocumentHeaderDateTime();
  }

  void resumeBill(HeldBill bill) {
    state = state.copyWith(
      items: List<CartItem>.from(bill.items),
      heldBills: state.heldBills.where((b) => b.id != bill.id).toList(),
      payments: List<PaymentEntry>.from(bill.payments),
      customerName: bill.customerName,
      clearCustomerName: bill.customerName == null,
      partyId: bill.partyId,
      clearPartyId: bill.partyId == null,
      orderType: bill.orderType,
    );
    state = _withTaxContext(state);
    unawaited(_localDataSource.deleteHeldBill(_businessId ?? '', bill.id));
    _syncSinglePaymentAmount();
  }

  Future<void> discardHeldBill(String id) async {
    final businessId = _businessId;
    if (businessId == null || businessId.isEmpty) return;

    await _localDataSource.deleteHeldBill(businessId, id);
    state = state.copyWith(
      heldBills: state.heldBills.where((b) => b.id != id).toList(),
    );
  }

  void updateBillDiscount(double percent) {
    final clamped = percent.clamp(0, 100).toDouble();
    state = state.copyWith(
      billDiscountPercent: clamped,
      billDiscountFixedAmount: 0,
    );
    _syncSinglePaymentAmount();
  }

  void updateBillDiscountAmount(double amount) {
    final taxable = state.taxableAmount;
    final clamped = amount.clamp(0, taxable).toDouble();
    state = state.copyWith(
      billDiscountFixedAmount: clamped,
      billDiscountPercent: 0,
    );
    _syncSinglePaymentAmount();
  }

  void updateTaxOption(String option) {
    final trimmed = option.trim();
    if (trimmed.isEmpty) return;
    state = state.copyWith(taxOption: trimmed);
    _syncSinglePaymentAmount();
  }

  void clearCart() {
    state = _freshDocumentHeaderFields(
      state.copyWith(
        items: [],
        payments: [],
        billDiscountPercent: 0,
        billDiscountFixedAmount: 0,
        clearReturnSourceDocumentId: true,
        clearReturnQtyBySourceLineId: true,
        clearReturnSourceDocumentsById: true,
        clearEditingDocumentId: true,
      ),
    );
  }

  void applyHydratedState(PosCartState hydrated) {
    final withContext = _withTaxContext(hydrated);
    state = withContext.copyWith(
      heldBills: state.heldBills,
      // A reopened inter-state bill keeps IGST even if party lookup misses.
      isInterState: hydrated.isInterState || withContext.isInterState,
    );
    _syncSinglePaymentAmount();
  }

  void clearReturnContext() {
    state = state.clearedReturnContext();
    _syncSinglePaymentAmount();
  }

  void selectReturnSourceDocument(SalesDocumentDto document) {
    final updatedDocs = Map<String, SalesDocumentDto>.from(
      state.returnSourceDocumentsById,
    )..[document.id] = document;
    state = state.copyWith(
      returnSourceDocumentId: document.id,
      returnSourceDocumentsById: updatedDocs,
    );
  }

  void updateReturnLineQuantity({
    required SalesDocumentDto sourceDocument,
    required String sourceLineId,
    required int quantity,
    required Map<String, PosItem> itemsById,
  }) {
    final updatedQtys = Map<String, int>.from(state.returnQtyBySourceLineId);
    if (quantity <= 0) {
      updatedQtys.remove(sourceLineId);
    } else {
      updatedQtys[sourceLineId] = quantity;
    }

    var updatedDocs = Map<String, SalesDocumentDto>.from(
      state.returnSourceDocumentsById,
    )..[sourceDocument.id] = sourceDocument;
    updatedDocs = pruneReturnSourceDocuments(
      sourceDocumentsById: updatedDocs,
      qtyBySourceLineId: updatedQtys,
    );

    final mergedItemsById = <String, PosItem>{
      for (final cartItem in state.items) cartItem.item.id: cartItem.item,
      ...itemsById,
    };
    final cartItems = buildReturnCartItems(
      sourceDocumentsById: updatedDocs,
      qtyBySourceLineId: updatedQtys,
      itemsById: mergedItemsById,
    );
    final shouldInferTax = state.items.isEmpty && cartItems.isNotEmpty;
    state = state.copyWith(
      returnSourceDocumentId: sourceDocument.id,
      returnSourceDocumentsById: updatedDocs,
      returnQtyBySourceLineId: updatedQtys,
      items: cartItems,
      taxOption: shouldInferTax
          ? inferReturnTaxOption(sourceDocument)
          : state.taxOption,
      isInterState: updatedDocs.values.any(sourceDocumentUsesIgst) ||
          _withTaxContext(state).isInterState,
    );
    _syncSinglePaymentAmount();
  }

  PosCartPasteResult pasteCartLines(List<CartItem> pasted) {
    if (pasted.isEmpty) {
      return const PosCartPasteResult(
        pastedLineCount: 0,
        skippedLineCount: 0,
      );
    }

    final merged = mergePastedCartLines(
      current: state.items,
      pasted: pasted,
      resolveLive: resolveLiveItem,
      canAddQuantity: _canAddQuantity,
    );
    if (merged.result.pastedLineCount > 0) {
      state = state.copyWith(items: merged.items);
      _syncSinglePaymentAmount();
    }
    return merged.result;
  }

  void updateInvoiceDate(DateTime date) {
    state = state.copyWith(
      documentDate: DateTime(date.year, date.month, date.day),
    );
  }

  void updateInvoiceTime(TimeOfDay time) {
    state = state.copyWith(invoiceTime: time);
  }

  void updateInvoiceNumberFromUser(String value) {
    state = state.copyWith(
      invoiceNumber: value,
      invoiceNumberMode: InvoiceNumberMode.manual,
    );
  }

  void enableManualInvoiceNumber(String seedValue) {
    state = state.copyWith(
      invoiceNumber: seedValue,
      invoiceNumberMode: InvoiceNumberMode.manual,
    );
  }

  void toggleInvoiceNumberMode(InvoiceNumberMode mode) {
    if (mode == InvoiceNumberMode.auto) {
      state = state.copyWith(
        invoiceNumber: 'Auto',
        invoiceNumberMode: mode,
      );
      return;
    }
    state = state.copyWith(invoiceNumberMode: mode);
  }

  void _refreshDocumentHeaderDateTime() {
    final now = DateTime.now();
    state = state.copyWith(
      documentDate: DateTime(now.year, now.month, now.day),
      clearInvoiceTime: true,
    );
  }

  void setCustomerName(String? name, {String? partyId}) {
    final walkIn = name == null || isWalkInCartCustomerName(name);
    final partyChanged = partyId != null && partyId != state.partyId;
    // Return lines are bound to the previous party's source invoice, so they
    // must be reset. For normal documents only the party should change.
    final resetReturn =
        (partyChanged || walkIn) &&
        state.orderType == SaleScreenOrderType.saleReturn;
    state = state.copyWith(
      customerName: walkIn ? null : name,
      clearCustomerName: walkIn,
      partyId: walkIn ? null : partyId,
      clearPartyId: walkIn || partyId == null,
      clearReturnSourceDocumentId: resetReturn,
      clearReturnQtyBySourceLineId: resetReturn,
      items: resetReturn ? const [] : null,
      payments: resetReturn ? const [] : null,
    );
    state = _withTaxContext(state);
    _syncSinglePaymentAmount();
  }

  /// Clears line items and applies [orderType] for navigation-driven new documents.
  void prepareNewDocument(SaleScreenOrderType orderType) {
    clearCart();
    setOrderType(orderType);
  }

  /// Switches document kind; party is validated at checkout, not here.
  void setOrderType(SaleScreenOrderType orderType) {
    final previousType = state.orderType;
    final enteringReturn = orderType == SaleScreenOrderType.saleReturn;
    final leavingReturn = previousType == SaleScreenOrderType.saleReturn;
    state = _freshDocumentHeaderFields(
      state.copyWith(
        orderType: orderType,
        invoiceNumber: 'Auto',
        invoiceNumberMode: InvoiceNumberMode.auto,
        clearReturnSourceDocumentId: enteringReturn || leavingReturn,
        clearReturnQtyBySourceLineId: enteringReturn || leavingReturn,
        items: enteringReturn || leavingReturn ? const [] : null,
        payments: enteringReturn || leavingReturn ? const [] : null,
      ),
    );
  }

  Future<PosSale> completeSale({bool clearCartOnSuccess = true}) async {
    if (state.items.isEmpty) {
      throw const PosRepositoryException(message: 'Cart is empty');
    }

    final businessId = ref.read(currentBusinessProvider)?.id;
    if (businessId == null || businessId.isEmpty) {
      throw const PosRepositoryException(
        message: 'No active business selected. Open a business first.',
      );
    }

    final repository = await ref.read(posRepositoryProvider.future);
    final useSystemDocumentDateTime = !ref.read(
      saleEditTransactionDateAndTimeEnabledProvider,
    );
    try {
      final itemIds = state.items.map((cartItem) => cartItem.item.id).toList();
      final sale = await repository.submitSale(
        cart: state,
        businessId: businessId,
        useSystemDocumentDateTime: useSystemDocumentDateTime,
      );
      if (clearCartOnSuccess) {
        clearCart();
      }
      unawaited(
        refreshAfterSaleMutation(
          ref,
          context: (
            partyId: sale.partyId,
            itemIds: itemIds,
          ),
        ),
      );
      return sale;
    } on PosRepositoryException {
      rethrow;
    } catch (error) {
      throw PosRepositoryException(
        message: OfflineUiMessages.messageFor(error),
      );
    }
  }

  void _syncSinglePaymentAmount() {
    if (state.payments.length == 1) {
      final mode = state.payments.first.mode;
      state = state.copyWith(
        payments: [PaymentEntry(mode: mode, amount: state.totalPayable)],
      );
    }
  }
}
