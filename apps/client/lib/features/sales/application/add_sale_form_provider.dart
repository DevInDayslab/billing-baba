import 'dart:async';

import 'package:billing_baba/core/providers/data_refresh.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/shared/tax/gst_supply.dart';
import 'package:billing_baba/features/settings/application/party_settings_provider.dart';
import 'package:billing_baba/features/hidden_ledger/application/hidden_ledger_service.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/application/party_wise_item_rate.dart';
import 'package:billing_baba/features/inventory/application/update_sale_price_from_transaction.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/loyalty/application/loyalty_service.dart';
import 'package:billing_baba/features/loyalty/loyalty_points_calculator.dart';
import 'package:billing_baba/features/loyalty/models/loyalty_dto.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/inventory/application/item_tier_prices_provider.dart';
import 'package:billing_baba/features/sales/application/invoice_tax_fallback_provider.dart';
import 'package:billing_baba/features/sales/application/sale_line_item_column_visibility_provider.dart';
import 'package:billing_baba/features/sales/application/sale_orders_provider.dart';
import 'package:billing_baba/features/pricing/models/price_tier.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/application/sale_transaction_features.dart';
import 'package:billing_baba/features/sales/application/sale_transaction_header_visibility.dart';
import 'package:billing_baba/features/sales/application/sale_transaction_totals_settings.dart';
import 'package:billing_baba/features/sales/utils/sale_invoice_totals.dart';
import 'package:billing_baba/features/sales/models/transaction_form_extras.dart';
import 'package:billing_baba/features/sales/utils/sale_payment_terms.dart';
import 'package:billing_baba/features/sales/application/sales_error_mapper.dart';
import 'package:billing_baba/features/sales/application/sales_service.dart';
import 'package:billing_baba/features/sales/models/add_sale_save_result.dart';
import 'package:billing_baba/features/sales/models/sale_form_attachment.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/item_name_autocomplete_field.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:billing_baba/features/sales/utils/sale_bill_tax.dart';
import 'package:billing_baba/features/sales/utils/sale_negative_stock_validation.dart';
import 'package:billing_baba/features/sales/utils/sale_line_item_catalog.dart';
import 'package:billing_baba/features/sales/utils/sale_mrp_pricing.dart';
import 'package:billing_baba/features/sales/utils/sale_wholesale_line_price.dart';
import 'package:billing_baba/features/settings/application/gst_tax_settings_provider.dart';
import 'package:billing_baba/features/settings/services/whatsapp_auto_notify.dart';
import 'package:billing_baba/shared/attachments/document_attachment_entity_type.dart';
import 'package:billing_baba/shared/attachments/transaction_attachment_actions.dart';
import 'package:billing_baba/shared/documents/document_line_id.dart';
import 'package:billing_baba/shared/documents/document_line_sync.dart';
import 'package:billing_baba/shared/forms/transaction_form_validation.dart';
import 'package:billing_baba/shared/forms/transaction_party_link.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'add_sale_form_provider.g.dart';

String _nextLineItemId() => newDocumentLineId();

AddSaleFormState _defaultFormState({String? documentId}) {
  final now = DateTime.now();
  return AddSaleFormState(
    documentId: documentId,
    invoiceNumber: 'Auto',
    invoiceDate: DateTime(now.year, now.month, now.day),
    invoiceTime: TimeOfDay.fromDateTime(now),
    items: [SaleLineItem.empty(id: _nextLineItemId())],
    isLoading: documentId != null,
  );
}

@riverpod
class AddSaleForm extends _$AddSaleForm {
  @override
  AddSaleFormState build({String sessionKey = 'default'}) {
    final businessState = _businessState;
    final initial = _defaultFormState();
    return businessState == null
        ? initial
        : initial.copyWith(stateOfSupply: businessState);
  }

  /// The business's registered state, or null when the profile has none.
  String? get _businessState {
    final value = ref.read(currentBusinessProvider)?.state?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  /// Inter-state when the place of supply differs from the business's state.
  bool get _isInterStateSupply => isInterStateSupply(
    businessState: _businessState,
    placeOfSupply: state.stateOfSupply,
  );

  /// State of supply is not stored on the document, so a reopened invoice
  /// takes it from the party, falling back to the business's own state.
  Future<String?> _stateOfSupplyFor(String? partyId) async {
    if (partyId != null && partyId.isNotEmpty) {
      final party = await _resolveParty(partyId);
      final partyState = party?.state.trim() ?? '';
      if (partyState.isNotEmpty) return partyState;
    }
    return _businessState;
  }

  Future<void> loadDocument(String documentId) => _loadDocument(documentId);

  Future<void> _loadDocument(String documentId) async {
    if (state.documentId == documentId && !state.isLoading) return;

    state = state.copyWith(isLoading: true, clearSaveError: true);
    try {
      await ref.read(itemTierPricesProvider.notifier).ensureInitialized();
      final service = await ref.read(salesServiceProvider.future);
      final loaded = await service.loadSaleForm(documentId);
      final items = await _resolveItemNames(loaded.items);
      final attachments = await loadTransactionAttachments(
        ref,
        entityType: DocumentAttachmentEntityType.sale.apiValue,
        entityId: documentId,
      );
      final stateOfSupply = await _stateOfSupplyFor(loaded.partyId);
      state = _withResolvedPartyTier(
        loaded.copyWith(
          items: items,
          stateOfSupply: stateOfSupply,
          attachedImages: attachments.images,
          attachedDocuments: attachments.documents,
          isLoading: false,
          showValidationErrors: kResetValidationOnLoad,
        ),
      );
      _scheduleHiddenLedgerBalanceRefresh();
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        saveError: SalesErrorMapper.messageFor(error),
      );
    }
  }

  Future<void> duplicateDocument(String sourceDocumentId) async {
    state = state.copyWith(isLoading: true, clearSaveError: true);
    try {
      await ref.read(itemTierPricesProvider.notifier).ensureInitialized();
      final service = await ref.read(salesServiceProvider.future);
      final loaded = await service.loadSaleForm(sourceDocumentId);
      final items = await _resolveItemNames(loaded.items);
      final now = DateTime.now();
      final stateOfSupply = await _stateOfSupplyFor(loaded.partyId);
      state = _withResolvedPartyTier(
        loaded.copyWith(
          stateOfSupply: stateOfSupply,
          clearDocumentId: true,
          invoiceNumber: 'Auto',
          invoiceNumberMode: InvoiceNumberMode.auto,
          invoiceDate: DateTime(now.year, now.month, now.day),
          invoiceTime: TimeOfDay.fromDateTime(now),
          items: _cloneLineItemsForDuplicate(items),
          attachedImages: const [],
          attachedDocuments: const [],
          clearAttachedSaleOrderIds: true,
          isLoading: false,
          isDirty: false,
          showValidationErrors: false,
        ),
      );
      _scheduleHiddenLedgerBalanceRefresh();
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        saveError: SalesErrorMapper.messageFor(error),
      );
    }
  }

  Future<void> attachSaleOrders(List<String> orderIds) async {
    if (orderIds.isEmpty) return;

    state = state.copyWith(isLoading: true, clearSaveError: true);
    try {
      await ref.read(itemTierPricesProvider.notifier).ensureInitialized();
      final service = await ref.read(salesServiceProvider.future);
      final loadedForms = <AddSaleFormState>[];
      for (final orderId in orderIds) {
        loadedForms.add(await service.loadSaleForm(orderId));
      }

      final mergedItems = <SaleLineItem>[];
      for (final form in loadedForms) {
        mergedItems.addAll(_cloneFilledLineItems(form.items));
      }

      final items = mergedItems.isEmpty
          ? [SaleLineItem.empty(id: _nextLineItemId())]
          : [
              ...await _resolveItemNames(mergedItems),
              SaleLineItem.empty(id: _nextLineItemId()),
            ];

      final first = loadedForms.first;
      final now = DateTime.now();
      state = _withResolvedPartyTier(
        first.copyWith(
          clearDocumentId: true,
          invoiceNumber: 'Auto',
          invoiceNumberMode: InvoiceNumberMode.auto,
          invoiceDate: DateTime(now.year, now.month, now.day),
          invoiceTime: TimeOfDay.fromDateTime(now),
          items: items,
          attachedImages: const [],
          attachedDocuments: const [],
          attachedSaleOrderIds: orderIds,
          isLoading: false,
          isDirty: false,
          showValidationErrors: false,
        ),
      );
      _scheduleHiddenLedgerBalanceRefresh();
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        saveError: SalesErrorMapper.messageFor(error),
      );
    }
  }

  List<SaleLineItem> _cloneLineItemsForDuplicate(List<SaleLineItem> items) {
    final cloned = _cloneFilledLineItems(items);
    if (cloned.isEmpty) {
      return [SaleLineItem.empty(id: _nextLineItemId())];
    }

    return [
      ...cloned,
      SaleLineItem.empty(id: _nextLineItemId()),
    ];
  }

  List<SaleLineItem> _cloneFilledLineItems(List<SaleLineItem> items) {
    final filled = items
        .where((line) => line.itemName.trim().isNotEmpty || line.qty > 0)
        .toList();

    return [
      for (final line in filled)
        SaleLineItem(
          id: _nextLineItemId(),
          itemId: line.itemId,
          itemName: line.itemName,
          serialNo: line.serialNo,
          description: line.description,
          batchNo: line.batchNo,
          modelNo: line.modelNo,
          expDate: line.expDate,
          mfgDate: line.mfgDate,
          mrp: line.mrp,
          size: line.size,
          qty: line.qty,
          unit: line.unit,
          pricePerUnit: line.pricePerUnit,
          priceIsTaxInclusive: line.priceIsTaxInclusive,
          discountPercent: line.discountPercent,
          taxPercent: line.taxPercent,
          isConfirmed: true,
          priceManuallyOverridden: line.priceManuallyOverridden,
          freeQty: line.freeQty,
          packetCount: line.packetCount,
        ),
    ];
  }

  Future<List<SaleLineItem>> _resolveItemNames(List<SaleLineItem> items) async {
    final inventory = ref.read(inventoryItemListProvider);
    final itemNames = {for (final item in inventory) item.id: item.name};

    return [
      for (final line in items)
        if (line.itemId != null && line.itemName.isEmpty)
          line.copyWith(itemName: itemNames[line.itemId] ?? '')
        else
          line,
    ];
  }

  Future<PartyModel?> _resolveParty(String partyId) async {
    final fromList = ref
        .read(partiesListProvider)
        .where((party) => party.id == partyId)
        .firstOrNull;
    if (fromList != null) return fromList;

    return (await ref.read(
      partyPickerListProvider.future,
    )).where((party) => party.id == partyId).firstOrNull;
  }

  SaleLoyaltyResultDto? _resolveSaleLoyalty({
    required PartyModel? party,
    required SaleLoyaltyResultDto? apiLoyalty,
    required double invoiceTotal,
    required double loyaltyPointsUsed,
    required double loyaltyPointsAvailable,
  }) {
    if (!LoyaltyRules.isEligibleParty(party)) return apiLoyalty;

    if (apiLoyalty != null) return apiLoyalty;

    final earned = LoyaltyPointsCalculator.earnedForSpend(invoiceTotal);
    if (earned <= 0) return null;

    final available = loyaltyPointsAvailable - loyaltyPointsUsed + earned;
    return SaleLoyaltyResultDto(
      earnedPoints: earned.toString(),
      redeemedPoints: loyaltyPointsUsed.toStringAsFixed(0),
      pointsAvailable: available.toStringAsFixed(0),
    );
  }

  Future<void> _applyLoyaltyAfterSale({
    required String partyId,
    required SaleLoyaltyResultDto loyalty,
  }) async {
    applySaleLoyaltyToCache(
      ref,
      partyId: partyId,
      loyalty: loyalty,
    );
    ref.invalidate(partyLoyaltyBalanceProvider(partyId));
    unawaited(ref.read(partyLoyaltyBalanceProvider(partyId).future));
    await _refreshLoyaltyAvailable(partyId);
  }

  Map<String, String> _itemNameToId() {
    final items = ref.read(inventoryItemListProvider);
    return {for (final item in items) item.name.trim(): item.id};
  }

  String? _partyTierForId(String? partyId) {
    if (partyId == null || partyId.isEmpty) return null;
    return ref
        .read(partiesListProvider)
        .where((party) => party.id == partyId)
        .map((party) => party.defaultPriceTier)
        .firstOrNull;
  }

  AddSaleFormState _withResolvedPartyTier(AddSaleFormState form) {
    final tier = _partyTierForId(form.partyId);
    return form.copyWith(
      partyPriceTier: tier,
      clearPartyPriceTier: tier == null,
    );
  }

  void updateBillingName(String value) {
    final clearPartyId = shouldClearPartyIdOnNameEdit(
      newName: value,
      previousName: state.billingName,
      currentPartyId: state.partyId,
    );
    state = state.copyWith(
      billingName: value,
      isDirty: true,
      clearSaveError: true,
      clearPartyId: clearPartyId,
    );
    if (value.trim().isEmpty) {
      clearPartyLink();
    }
  }

  void updatePhone(String value) {
    final sanitized = Validators.sanitizePhoneInput(value);
    state = state.copyWith(
      phone: sanitized,
      isDirty: true,
      clearSaveError: true,
    );
    _tryMatchPartyByPhone(sanitized);
  }

  void _tryMatchPartyByPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10) return;

    final parties = ref.read(partiesListProvider);
    final match = parties.where((party) {
      final partyDigits = party.phone.replaceAll(RegExp(r'\D'), '');
      return partyDigits == digits ||
          (partyDigits.length >= 10 &&
              digits.length >= 10 &&
              partyDigits.endsWith(digits.substring(digits.length - 10)));
    }).firstOrNull;

    if (match != null) {
      applyPartyDetails(match);
      unawaited(_refreshLoyaltyAvailable(match.id, party: match));
    }
  }

  double _cachedLoyaltyAvailable(String partyId) {
    return ref
            .read(partyLoyaltyBalanceCacheProvider)[partyId]
            ?.availablePoints ??
        0;
  }

  Future<void> _refreshLoyaltyAvailable(
    String partyId, {
    PartyModel? party,
  }) async {
    try {
      final resolvedParty =
          party ??
          ref
              .read(partiesListProvider)
              .where((item) => item.id == partyId)
              .firstOrNull ??
          (await ref.read(
            partyPickerListProvider.future,
          )).where((item) => item.id == partyId).firstOrNull;

      if (resolvedParty != null &&
          !LoyaltyRules.isEligibleParty(resolvedParty)) {
        if (!ref.mounted) return;
        state = state.copyWith(
          loyaltyPointsAvailable: 0,
          loyaltyPointsUsed: 0,
          loyaltyPointsEnabled: false,
        );
        return;
      }

      final cachedAvailable = _cachedLoyaltyAvailable(partyId);
      if (cachedAvailable > 0 && ref.mounted) {
        state = state.copyWith(loyaltyPointsAvailable: cachedAvailable);
      }

      final balance = await ref.read(
        partyLoyaltyBalanceProvider(partyId).future,
      );
      if (!ref.mounted) return;
      state = state.copyWith(loyaltyPointsAvailable: balance.availablePoints);
    } on Object {
      final cachedAvailable = _cachedLoyaltyAvailable(partyId);
      if (!ref.mounted) return;
      if (cachedAvailable > 0) {
        state = state.copyWith(loyaltyPointsAvailable: cachedAvailable);
      }
    }
  }

  void updateGstin(String value) {
    state = state.copyWith(gstin: value, isDirty: true);
  }

  void updateEmail(String value) {
    state = state.copyWith(email: value, isDirty: true);
  }

  void updateBusinessName(String value) {
    state = state.copyWith(businessName: value, isDirty: true);
  }

  void updateParty({required String partyId, required String partyName}) {
    final parties = ref.read(partiesListProvider);
    final party = parties.where((item) => item.id == partyId).firstOrNull;
    if (party != null) {
      applyPartyDetails(party);
      unawaited(_refreshLoyaltyAvailable(party.id, party: party));
      return;
    }

    state = state.copyWith(
      partyId: partyId,
      billingName: partyName,
      clearPartyPriceTier: true,
      loyaltyPointsAvailable: _cachedLoyaltyAvailable(partyId),
      loyaltyPointsUsed: 0,
      loyaltyPointsEnabled: false,
      isDirty: true,
      clearSaveError: true,
    );
    unawaited(_repriceLineItemsForPartyTierAsync());
    unawaited(_refreshLoyaltyAvailable(partyId));
    unawaited(_refreshHiddenLedgerBalance(partyId));
  }

  Future<String?> _ensurePartyLinked({required bool requireParty}) async {
    if (!requireParty &&
        state.billingName.trim().isEmpty &&
        (state.partyId == null || state.partyId!.isEmpty)) {
      return null;
    }

    var parties = ref.read(partiesListProvider);
    var resolved = resolveTransactionParty(
      parties: parties,
      partyId: state.partyId,
      partyName: state.billingName,
    );

    if (resolved == null) {
      try {
        parties = await ref.read(partyPickerListProvider.future);
        resolved = resolveTransactionParty(
          parties: parties,
          partyId: state.partyId,
          partyName: state.billingName,
        );
      } on Object {
        // Best-effort refresh before save.
      }
    }

    if (resolved == null) {
      if (requireParty) {
        if (state.billingName.trim().isEmpty) return kPartyValidationMessage;
        return 'Select a valid party from the list.';
      }
      return null;
    }

    if (resolved.id != state.partyId ||
        resolved.name != state.billingName ||
        state.partyId == null) {
      applyPartyDetails(resolved);
    }
    return null;
  }

  void applyPartyDetails(PartyModel party) {
    final canViewHiddenLedger = ref.read(canUseHiddenLedgerProvider);
    final loyaltyAvailable = LoyaltyRules.isEligibleParty(party)
        ? _cachedLoyaltyAvailable(party.id)
        : 0.0;

    state = state.copyWith(
      partyId: party.id,
      billingName: party.name,
      phone: Validators.normalizeIndianPhone(party.phone) ?? '',
      billingAddress: party.billingAddress.isNotEmpty
          ? party.billingAddress
          : party.addressLine,
      shippingAddress: party.shippingAddress.isNotEmpty
          ? party.shippingAddress
          : party.shippingAddressLine,
      stateOfSupply: party.state.isNotEmpty ? party.state : state.stateOfSupply,
      gstin: party.gstin,
      email: party.email,
      businessName: party.additionalField1.isNotEmpty
          ? party.additionalField1
          : party.name,
      creditLimit: PartyModel.displayCreditLimit(
        hasCustomCreditLimit: party.hasCustomCreditLimit,
        creditLimit: party.creditLimit,
      ),
      outstanding: PartyModel.displayOutstanding(party.balance),
      partyPriceTier: party.defaultPriceTier,
      loyaltyPointsAvailable: loyaltyAvailable,
      loyaltyPointsUsed: 0,
      loyaltyPointsEnabled: false,
      hiddenLedgerBalance: canViewHiddenLedger ? party.unrecoveredAmount : 0,
      clearHiddenLedgerBalance: !canViewHiddenLedger,
      isDirty: true,
      clearSaveError: true,
    );
    unawaited(_repriceLineItemsForPartyTierAsync());
    unawaited(_refreshLoyaltyAvailable(party.id, party: party));
    unawaited(_refreshHiddenLedgerBalance(party.id));
  }

  void _scheduleHiddenLedgerBalanceRefresh() {
    final partyId = state.partyId;
    if (partyId == null || partyId.isEmpty) return;
    unawaited(_refreshHiddenLedgerBalance(partyId));
  }

  Future<void> _refreshHiddenLedgerBalance(String partyId) async {
    if (!ref.read(canUseHiddenLedgerProvider)) {
      state = state.copyWith(clearHiddenLedgerBalance: true);
      return;
    }

    try {
      final service = await ref.read(hiddenLedgerServiceProvider.future);
      final summary = await service.getPartySummary(partyId);
      if (!ref.mounted) return;
      state = state.copyWith(hiddenLedgerBalance: summary.hiddenLedgerBalance);
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(clearHiddenLedgerBalance: true);
    }
  }

  Future<void> _repriceLineItemsForPartyTierAsync() async {
    await ref.read(itemTierPricesProvider.notifier).ensureInitialized();
    _repriceLineItemsForPartyTier();
  }

  bool get _itemWholesaleSettingEnabled =>
      ref.read(itemSettingsProvider).value?.wholesalePrice ??
      ItemSettings.defaults().wholesalePrice;

  ItemSettings get _itemSettings =>
      ref.read(itemSettingsProvider).value ?? ItemSettings.defaults();

  bool get _calculateSalePriceFromMrpDisc =>
      _itemSettings.vyapar.mrpEnabled &&
      _itemSettings.vyapar.calculateSalePriceFromMrpDisc;

  bool get _useMrpForBatchTracking =>
      _itemSettings.vyapar.mrpEnabled &&
      _itemSettings.vyapar.useMrpForBatchTracking;

  SaleLineItem _repriceLineForWholesaleIfNeeded(SaleLineItem line) {
    final itemId = line.itemId;
    if (itemId == null || itemId.isEmpty) return line;

    final inventory = ref
        .read(inventoryItemListProvider)
        .where((item) => item.id == itemId)
        .firstOrNull;
    if (inventory == null) return line;

    final tierStore = ref.read(itemTierPricesProvider).value ?? {};
    final catalog = saleItemOptionFromInventory(
      inventory,
      tierPrices: tierStore[itemId] ?? const {},
    );

    return repriceSaleLineForWholesaleRules(
      line: line,
      catalog: catalog,
      itemWholesaleSettingEnabled: _itemWholesaleSettingEnabled,
      invoiceWholesaleToggle: state.useWholesalePriceOnInvoice,
      partyPriceTier: state.partyPriceTier,
    );
  }

  SaleLineItem _repriceLineForMrpIfNeeded(SaleLineItem line) {
    final itemId = line.itemId;
    if (itemId == null || itemId.isEmpty) return line;

    final inventory = ref
        .read(inventoryItemListProvider)
        .where((item) => item.id == itemId)
        .firstOrNull;
    if (inventory == null) return line;

    final tierStore = ref.read(itemTierPricesProvider).value ?? {};
    final catalog = saleItemOptionFromInventory(
      inventory,
      tierPrices: tierStore[itemId] ?? const {},
    );

    return repriceSaleLineForMrpRules(
      line: line,
      catalog: catalog,
      calculateSalePriceFromMrpDisc: _calculateSalePriceFromMrpDisc,
      useMrpForBatchTracking: _useMrpForBatchTracking,
      itemWholesaleSettingEnabled: _itemWholesaleSettingEnabled,
      invoiceWholesaleToggle: state.useWholesalePriceOnInvoice,
      partyPriceTier: state.partyPriceTier,
    );
  }

  List<PaymentTermSetting> _configuredPaymentTerms() {
    final settings = ref.read(saleInvoiceSettingsProvider).value;
    return settings?.formExtras.paymentTerms ??
        TransactionFormExtras.defaults().paymentTerms;
  }

  SaleInvoiceTotals _invoiceTotals() {
    return computeSaleInvoiceTotals(
      form: state,
      settings: ref.read(saleTransactionTotalsSettingsProvider),
    );
  }

  double _invoiceTotalAfterLoyalty() {
    final grand = _invoiceTotals().grandTotal;
    return (grand - state.loyaltyDiscount).clamp(0, double.infinity);
  }

  DateTime? _dueDateForCurrentPaymentTerms(DateTime? invoiceDate) {
    final features = ref.read(saleTransactionFeaturesProvider);
    if (!features.dueDatesAndPaymentTerms) return null;
    if (invoiceDate == null || state.saleType == SaleType.cash) return null;
    return dueDateFromPaymentTerm(
      invoiceDate: invoiceDate,
      termName: state.paymentTerms,
      terms: _configuredPaymentTerms(),
    );
  }

  Future<void> _repriceLineItemsForPartyTier() async {
    final fallback = await readInvoiceFallbackTaxPercent(ref);
    final tierStore = ref.read(itemTierPricesProvider).value ?? {};
    final inventory = ref.read(inventoryItemListProvider);
    final inventoryById = {for (final item in inventory) item.id: item};

    final partyId = state.partyId;
    final partyWiseByItem = partyId != null && partyId.isNotEmpty
        ? await readPartyWiseLastSaleUnitPricesForItems(
            ref,
            partyId: partyId,
            itemIds: state.items.map((l) => l.itemId).whereType<String>(),
          )
        : const <String, PartyWiseRate>{};

    final items = state.items.map((line) {
      if (line.priceManuallyOverridden || line.itemId == null) return line;

      final inventoryItem = inventoryById[line.itemId];
      if (inventoryItem == null) return line;

      final catalogItem = saleItemOptionFromInventory(
        inventoryItem,
        tierPrices: tierStore[line.itemId!] ?? const {},
      );
      return applyCatalogItemToLine(
        line,
        catalogItem,
        partyPriceTier: state.partyPriceTier,
        resetQtyWhenEmpty: false,
        fallbackTaxPercent: fallback,
        partyWiseUnitPrice: partyWiseByItem[line.itemId]?.price,
        partyWiseTaxInclusive: partyWiseByItem[line.itemId]?.taxInclusive,
        itemWholesaleSettingEnabled: _itemWholesaleSettingEnabled,
        invoiceWholesaleToggle: state.useWholesalePriceOnInvoice,
        calculateSalePriceFromMrpDisc: _calculateSalePriceFromMrpDisc,
        useMrpForBatchTracking: _useMrpForBatchTracking,
        lineTaxEnabled: ref.read(lineTaxFromItemsEnabledProvider),
      );
    }).toList();

    state = state.copyWith(items: items);
  }

  void clearPartyLink() {
    state = state.copyWith(
      clearPartyId: true,
      phone: '',
      billingAddress: '',
      shippingAddress: '',
      gstin: '',
      email: '',
      businessName: '',
      creditLimit: '',
      outstanding: '',
      clearPartyPriceTier: true,
      loyaltyPointsAvailable: 0,
      loyaltyPointsUsed: 0,
      loyaltyPointsEnabled: false,
      isDirty: true,
      clearHiddenLedgerBalance: true,
    );
    unawaited(_repriceLineItemsForPartyTierAsync());
  }

  void updateAddresses({String? billing, String? shipping}) {
    state = state.copyWith(
      billingAddress: billing ?? state.billingAddress,
      shippingAddress: shipping ?? state.shippingAddress,
      isDirty: true,
    );
  }

  void toggleSaleType(SaleType type) {
    final payments = [...state.payments];
    if (payments.isEmpty) {
      payments.add(const SalePaymentEntry(type: 'Cash'));
    }

    final dueDate = type == SaleType.cash
        ? null
        : (_dueDateForCurrentPaymentTerms(state.invoiceDate) ?? state.dueDate);

    state = state.copyWith(
      saleType: type,
      dueDate: dueDate,
      receivedEnabled: type == SaleType.credit && state.receivedEnabled,
      payments: type == SaleType.cash
          ? [
              payments.first.copyWith(
                type: 'Cash',
                amount: _invoiceTotalAfterLoyalty(),
              ),
            ]
          : payments,
      isDirty: true,
    );
  }

  void updateInvoiceNumber(String value) {
    state = state.copyWith(invoiceNumber: value, isDirty: true);
  }

  void updateInvoiceNumberFromUser(String value) {
    state = state.copyWith(
      invoiceNumber: value,
      invoiceNumberMode: InvoiceNumberMode.manual,
      isDirty: true,
    );
  }

  void toggleInvoiceNumberMode(InvoiceNumberMode mode) {
    if (mode == InvoiceNumberMode.auto) {
      state = state.copyWith(
        invoiceNumberMode: mode,
        invoiceNumber: 'Auto',
        isDirty: true,
      );
    } else {
      state = state.copyWith(invoiceNumberMode: mode, isDirty: true);
    }
  }

  /// Switches to manual numbering and seeds the field (e.g. current auto preview).
  void enableManualInvoiceNumber(String seedValue) {
    final trimmed = seedValue.trim();
    state = state.copyWith(
      invoiceNumberMode: InvoiceNumberMode.manual,
      invoiceNumber: trimmed.isEmpty ? state.invoiceNumber : trimmed,
      isDirty: true,
    );
  }

  void updateInvoiceDate(DateTime date) {
    final due = _dueDateForCurrentPaymentTerms(date);
    state = state.copyWith(
      invoiceDate: date,
      dueDate: due ?? state.dueDate,
      isDirty: true,
    );
  }

  void updateDueDate(DateTime? date) {
    state = state.copyWith(dueDate: date, isDirty: true);
  }

  void updateInvoiceTime(TimeOfDay time) {
    state = state.copyWith(invoiceTime: time, isDirty: true);
  }

  void updateStateOfSupply(String value) {
    state = state.copyWith(stateOfSupply: value, isDirty: true);
  }

  void updateEWayBillNo(String value) {
    state = state.copyWith(eWayBillNo: value, isDirty: true);
  }

  void updateCustomerPoNumber(String value) {
    state = state.copyWith(customerPoNumber: value, isDirty: true);
  }

  void updateRepeatInvoiceEnabled(bool enabled) {
    state = state.copyWith(repeatInvoiceEnabled: enabled, isDirty: true);
  }

  void updateRepeatInvoiceFrequency(String frequency) {
    state = state.copyWith(repeatInvoiceFrequency: frequency, isDirty: true);
  }

  void updateCustomerPoDate(DateTime? date) {
    state = state.copyWith(
      customerPoDate: date,
      clearCustomerPoDate: date == null,
      isDirty: true,
    );
  }

  /// Applies cash/credit default from transaction settings for a new sale only.
  void applyTransactionHeaderDefaultsForNewDocument() {
    if (state.documentId != null || state.isDirty) return;

    final header = ref.read(saleTransactionHeaderVisibilityProvider);
    final features = ref.read(saleTransactionFeaturesProvider);
    final totalsSettings = ref.read(saleTransactionTotalsSettingsProvider);
    final settings = ref.read(saleInvoiceSettingsProvider).value;
    final target = header.cashSaleByDefault ? SaleType.cash : SaleType.credit;

    final payments = [...state.payments];
    if (payments.isEmpty) {
      payments.add(const SalePaymentEntry(type: 'Cash'));
    }

    var next = state;
    if (next.saleType != target) {
      next = next.copyWith(
        saleType: target,
        dueDate: target == SaleType.cash ? null : next.dueDate,
        receivedEnabled: target == SaleType.credit && next.receivedEnabled,
        payments: target == SaleType.cash
            ? [
                payments.first.copyWith(
                  type: 'Cash',
                  amount: computeSaleInvoiceTotals(
                    form: next,
                    settings: ref.read(saleTransactionTotalsSettingsProvider),
                  ).grandTotal,
                ),
              ]
            : payments,
      );
    }

    if (features.termsAndConditionsEnabled && settings != null) {
      next = next.copyWith(termsText: settings.termsAndConditionsText);
    }

    if (features.dueDatesAndPaymentTerms) {
      final terms = _configuredPaymentTerms();
      final defaultTerm = resolvePaymentTermSetting(next.paymentTerms, terms);
      final due = target == SaleType.cash
          ? null
          : _dueDateForCurrentPaymentTerms(next.invoiceDate) ??
                (next.invoiceDate != null
                    ? dueDateFromPaymentTerm(
                        invoiceDate: next.invoiceDate!,
                        termName: defaultTerm.name,
                        terms: terms,
                      )
                    : null);
      next = next.copyWith(
        paymentTerms: defaultTerm.name,
        dueDate: due,
      );
    }

    if (!totalsSettings.transactionWiseTax && next.taxOption != 'NONE') {
      next = next.copyWith(
        taxOption: 'NONE',
        items: applyBillTaxOptionToSaleItems(next.items, 'NONE'),
      );
    }

    next = next.copyWith(
      roundOff: totalsSettings.roundOffTransactionAmount,
      isDirty: false,
    );

    state = next;
  }

  void setUseWholesalePriceOnInvoice(bool value) {
    if (state.useWholesalePriceOnInvoice == value) return;
    state = state.copyWith(useWholesalePriceOnInvoice: value, isDirty: true);
    unawaited(_repriceLineItemsForPartyTierAsync());
  }

  void updatePaymentTerms(String value) {
    final due = _dueDateForCurrentPaymentTerms(state.invoiceDate);
    state = state.copyWith(
      paymentTerms: value,
      dueDate: due ?? state.dueDate,
      isDirty: true,
    );
  }

  void updateTermsTitle(String value) {
    state = state.copyWith(termsTitle: value, isDirty: true);
  }

  void updateTermsText(String value) {
    state = state.copyWith(termsText: value, isDirty: true);
  }

  void updateGodown(String value, {String? godownId}) {
    state = state.copyWith(
      godown: value,
      godownId: godownId,
      isDirty: true,
    );
  }

  void updateTaxOption(String value) {
    if (!ref.read(saleTransactionTotalsSettingsProvider).transactionWiseTax) {
      return;
    }
    state = state.copyWith(
      taxOption: value,
      items: applyBillTaxOptionToSaleItems(state.items, value),
      isDirty: true,
      clearSaveError: true,
    );
  }

  void updateTransactionDiscountPercent(double value) {
    if (!ref
        .read(saleTransactionTotalsSettingsProvider)
        .transactionWiseDiscount) {
      return;
    }
    final clamped = value.clamp(0, 100).toDouble();
    state = state.copyWith(
      transactionDiscountPercent: clamped,
      items: clearLineDiscountPercents(state.items),
      isDirty: true,
      clearSaveError: true,
    );
  }

  void addLineItem() {
    final items = [...state.items, SaleLineItem.empty(id: _nextLineItemId())];
    state = state.copyWith(items: items, isDirty: true);
  }

  void removeLineItem(int index) {
    if (index < 0 || index >= state.items.length) return;
    final items = [...state.items]..removeAt(index);
    if (items.isEmpty) {
      items.add(SaleLineItem.empty(id: _nextLineItemId()));
    }
    state = state.copyWith(items: items, isDirty: true);
  }

  void updateLineItem(int index, SaleLineItem item) {
    if (index < 0 || index >= state.items.length) return;
    final previous = state.items[index];
    final repriced = _repriceLineForMrpIfNeeded(
      _repriceLineForWholesaleIfNeeded(item),
    );
    final items = [...state.items];
    items[index] = repriced;
    final clearBillTax =
        item.taxPercent > 0 && isBillLevelTaxActive(state.taxOption);
    state = state.copyWith(
      items: items,
      taxOption: clearBillTax ? 'NONE' : state.taxOption,
      isDirty: true,
      clearSaveError: true,
    );
    rememberInvoiceLineTaxIfChanged(ref, previous, repriced);
  }

  Future<void> selectCatalogItem(
    int index,
    SaleItemOption catalogItem, {
    String? lineId,
  }) async {
    if (index < 0 || index >= state.items.length) return;
    final line = state.items[index];
    // Use cached tax only — never await remote commerce settings here.
    // Offline / unreachable API must not prevent adding a selected item.
    final fallback = ref.read(invoiceFallbackTaxPercentProvider).value;
    final partyWisePrice = await readPartyWiseLastSaleUnitPrice(
      ref,
      partyId: state.partyId,
      itemId: catalogItem.id,
    );
    final applied = applyCatalogItemToLine(
      line,
      catalogItem,
      partyPriceTier: state.partyPriceTier,
      fallbackTaxPercent: fallback,
      partyWiseUnitPrice: partyWisePrice?.price,
      partyWiseTaxInclusive: partyWisePrice?.taxInclusive,
      itemWholesaleSettingEnabled: _itemWholesaleSettingEnabled,
      invoiceWholesaleToggle: state.useWholesalePriceOnInvoice,
      calculateSalePriceFromMrpDisc: _calculateSalePriceFromMrpDisc,
      useMrpForBatchTracking: _useMrpForBatchTracking,
      lineTaxEnabled: ref.read(lineTaxFromItemsEnabledProvider),
    );
    if (applied.taxPercent > 0) {
      unawaited(rememberInvoiceLineTax(ref, applied.taxPercent));
    }
    // Warm tax prefs in background for later lines.
    unawaited(readInvoiceFallbackTaxPercent(ref));
    final targetIndex = resolveSaleLineIndex(
      state.items,
      fallbackIndex: index,
      lineId: lineId ?? line.id,
    );
    if (targetIndex == null) return;
    final items = selectCatalogItemOnSaleLines(
      items: state.items,
      targetIndex: targetIndex,
      appliedLine: applied,
      nextLineId: _nextLineItemId,
    );
    state = state.copyWith(items: items, isDirty: true, clearSaveError: true);
  }

  void confirmLineItem(int index) {
    if (index < 0 || index >= state.items.length) return;
    final items = [...state.items];
    items[index] = items[index].copyWith(isConfirmed: true);
    if (index == items.length - 1) {
      items.add(SaleLineItem.empty(id: _nextLineItemId()));
    }
    state = state.copyWith(items: items, isDirty: true);
  }

  void updatePaymentType(String type) => updatePaymentTypeAt(0, type);

  void updatePaymentAmount(double amount) => updatePaymentAmountAt(0, amount);

  void updatePaymentTypeAt(int index, String type) {
    if (index < 0) return;
    final payments = [...state.payments];
    while (payments.length <= index) {
      payments.add(const SalePaymentEntry(type: 'Cash'));
    }
    final isCash = type.toLowerCase() == 'cash';
    payments[index] = payments[index].copyWith(
      type: type,
      clearBankAccountId: isCash,
    );
    state = state.copyWith(payments: payments, isDirty: true);
  }

  void updatePaymentAmountAt(int index, double amount) {
    if (index < 0) return;
    final payments = [...state.payments];
    while (payments.length <= index) {
      payments.add(const SalePaymentEntry(type: 'Cash'));
    }
    payments[index] = payments[index].copyWith(amount: amount);
    state = state.copyWith(payments: payments, isDirty: true);
  }

  void updatePaymentBankAccountAt(int index, String? bankAccountId) {
    if (index < 0) return;
    final payments = [...state.payments];
    while (payments.length <= index) {
      payments.add(const SalePaymentEntry(type: 'Cash'));
    }
    payments[index] = payments[index].copyWith(
      bankAccountId: bankAccountId,
      clearBankAccountId: bankAccountId == null || bankAccountId.isEmpty,
    );
    state = state.copyWith(payments: payments, isDirty: true);
  }

  void addPaymentType() {
    final payments = [
      ...state.payments,
      const SalePaymentEntry(type: '', amount: 0),
    ];
    state = state.copyWith(payments: payments, isDirty: true);
  }

  void removePaymentAt(int index) {
    if (index <= 0 || index >= state.payments.length) return;
    final payments = [...state.payments]..removeAt(index);
    state = state.copyWith(payments: payments, isDirty: true);
  }

  void updateDescription(String value) {
    state = state.copyWith(description: value, isDirty: true);
  }

  void addImage(SaleFormAttachment attachment) {
    state = state.copyWith(
      attachedImages: [...state.attachedImages, attachment],
      isDirty: true,
    );
  }

  void removeImage(String id) {
    state = state.copyWith(
      attachedImages: state.attachedImages
          .where((image) => image.id != id)
          .toList(),
      isDirty: true,
    );
  }

  void updateImage(String id, String name) {
    state = state.copyWith(
      attachedImages: [
        for (final image in state.attachedImages)
          if (image.id == id) image.copyWith(name: name) else image,
      ],
      isDirty: true,
    );
  }

  void addDocument(SaleFormAttachment attachment) {
    state = state.copyWith(
      attachedDocuments: [...state.attachedDocuments, attachment],
      isDirty: true,
    );
  }

  void removeDocument(String id) {
    state = state.copyWith(
      attachedDocuments: state.attachedDocuments
          .where((document) => document.id != id)
          .toList(),
      isDirty: true,
    );
  }

  void updateDocument(String id, String name) {
    state = state.copyWith(
      attachedDocuments: [
        for (final document in state.attachedDocuments)
          if (document.id == id) document.copyWith(name: name) else document,
      ],
      isDirty: true,
    );
  }

  void toggleRoundOff({required bool value}) {
    state = state.copyWith(roundOff: value, isDirty: true);
  }

  void updateReceivedAmount(double value) {
    state = state.copyWith(receivedAmount: value, isDirty: true);
  }

  void toggleReceived({required bool enabled}) {
    state = state.copyWith(
      receivedEnabled: enabled,
      receivedAmount: enabled ? state.receivedAmount : 0,
      isDirty: true,
    );
  }

  void toggleLoyaltyPoints({required bool enabled}) {
    state = state.copyWith(
      loyaltyPointsEnabled: enabled,
      loyaltyPointsUsed: enabled ? state.loyaltyPointsUsed : 0,
      isDirty: true,
    );
  }

  void updateLoyaltyPointsUsed(double value) {
    final max = state.maxRedeemablePoints;
    final clamped = value.clamp(0, max).toDouble();
    state = state.copyWith(
      loyaltyPointsUsed: clamped,
      loyaltyPointsEnabled: clamped > 0,
      isDirty: true,
    );
  }

  void useMaxLoyaltyPoints() {
    final max = state.maxRedeemablePoints;
    state = state.copyWith(
      loyaltyPointsUsed: max,
      loyaltyPointsEnabled: max > 0,
      isDirty: true,
    );
  }

  bool validate({bool finalize = false, bool requirePhone = true}) {
    final hasLines = state.hasValidLineItems;
    final hasParty = state.partyId != null && state.partyId!.isNotEmpty;
    final hasPhone = !requirePhone || state.hasValidPhone;

    final isValid = hasLines && hasPhone && (!finalize || hasParty);
    if (!isValid) {
      state = state.copyWith(showValidationErrors: true);
    }
    return isValid;
  }

  String? _validationError({bool finalize = false, bool requirePhone = true}) {
    return buildTransactionValidationError(
      hasValidLineItems: state.hasValidLineItems,
      hasValidPhone: state.hasValidPhone,
      hasValidParty: state.partyId != null && state.partyId!.isNotEmpty,
      requirePhone: requirePhone,
      requireParty: finalize,
    );
  }

  Future<String?> saveDraft() async {
    if (state.isSaving) return null;
    final partyError = await _ensurePartyLinked(requireParty: false);
    if (partyError != null) {
      state = state.copyWith(showValidationErrors: true, saveError: partyError);
      return partyError;
    }
    if (!validate()) return _validationError();

    state = state.copyWith(isSaving: true, clearSaveError: true);
    try {
      final service = await ref.read(salesServiceProvider.future);
      final isGstFormal = ref.read(gstFormalDocumentProvider);
      final calculateTaxOnMrp =
          _itemSettings.vyapar.mrpEnabled &&
          _itemSettings.itemWiseTax &&
          _itemSettings.calculateTaxBasedOnMrp;
      final document = await service.saveDraft(
        state,
        itemNameToId: _itemNameToId(),
        isGstFormal: isGstFormal,
        calculateTaxBasedOnMrp: calculateTaxOnMrp,
        isInterState: _isInterStateSupply,
      );
      final synced = await syncTransactionAttachments(
        ref,
        entityType: DocumentAttachmentEntityType.sale.apiValue,
        entityId: document.id,
        images: state.attachedImages,
        documents: state.attachedDocuments,
      );
      state = state.copyWith(
        documentId: document.id,
        items: bindSaleServerLineIds(state.items, document.lines),
        attachedImages: synced?.images ?? state.attachedImages,
        attachedDocuments: synced?.documents ?? state.attachedDocuments,
        isSaving: false,
        isDirty: false,
      );
      await _refreshAfterSaleMutation();
      return null;
    } catch (error) {
      final message = SalesErrorMapper.messageFor(error);
      state = state.copyWith(isSaving: false, saveError: message);
      return message;
    }
  }

  Future<void> _refreshAfterSaleMutation() async {
    final itemIds = state.items
        .map((line) => line.itemId)
        .whereType<String>()
        .where((id) => id.isNotEmpty);
    await refreshAfterSaleMutation(
      ref,
      context: (
        partyId: state.partyId,
        itemIds: itemIds,
      ),
    );
  }

  Future<AddSaleSaveResult> saveInvoice({
    bool finalize = true,
    String? shortPaymentHandling,
    double? shortfallAmount,
    double hiddenLedgerRecoveryAmount = 0,

    /// Lite Sale lets the phone stay blank; a typed number is still checked
    /// by the caller.
    bool requirePhone = true,
  }) async {
    if (state.isSaving) return const AddSaleSaveResult();

    final partyError = await _ensurePartyLinked(requireParty: finalize);
    if (partyError != null) {
      state = state.copyWith(showValidationErrors: true, saveError: partyError);
      return AddSaleSaveResult(error: partyError);
    }

    if (!validate(finalize: finalize, requirePhone: requirePhone)) {
      return AddSaleSaveResult(
        error: _validationError(finalize: finalize, requirePhone: requirePhone),
      );
    }

    if (finalize) {
      final stockError = validateSaleLinesForNegativeStock(ref, state.items);
      if (stockError != null) {
        state = state.copyWith(
          showValidationErrors: true,
          saveError: stockError,
        );
        return AddSaleSaveResult(error: stockError);
      }
    }

    state = state.copyWith(isSaving: true, clearSaveError: true);
    try {
      final service = await ref.read(salesServiceProvider.future);
      final partyId = state.partyId;

      var earnedLoyaltyPoints = 0;
      var pointsAvailable = 0.0;
      var loyaltyPointsUsedForExpense = 0.0;
      if (finalize) {
        final linesForCatalogPrice = List<SaleLineItem>.from(state.items);
        final invoiceTotal = _invoiceTotalAfterLoyalty();
        final loyaltyPointsUsed = state.loyaltyPointsUsed;
        loyaltyPointsUsedForExpense = loyaltyPointsUsed;
        final loyaltyPointsAvailable = state.loyaltyPointsAvailable;
        final party = partyId != null ? await _resolveParty(partyId) : null;

        final isGstFormal = ref.read(gstFormalDocumentProvider);
        final result = await service.createAndFinalizeSale(
          state,
          partyId: partyId,
          itemNameToId: _itemNameToId(),
          godownId: state.godownId,
          isGstFormal: isGstFormal,
          loyaltyPointsRedeemed: loyaltyPointsUsed,
          shortPaymentHandling: shortPaymentHandling,
          shortfallAmount: shortfallAmount,
          isInterState: _isInterStateSupply,
        );

        if (partyId != null &&
            partyId.isNotEmpty &&
            hiddenLedgerRecoveryAmount > 0) {
          final hiddenLedgerService = await ref.read(
            hiddenLedgerServiceProvider.future,
          );
          await hiddenLedgerService.recoverFromSale(
            partyId: partyId,
            saleId: result.document.id,
            amount: hiddenLedgerRecoveryAmount,
          );
          ref.invalidate(partyHiddenLedgerSummaryProvider(partyId));
        }

        final loyalty = _resolveSaleLoyalty(
          party: party,
          apiLoyalty: result.loyalty,
          invoiceTotal: invoiceTotal,
          loyaltyPointsUsed: loyaltyPointsUsed,
          loyaltyPointsAvailable: loyaltyPointsAvailable,
        );

        earnedLoyaltyPoints =
            loyalty?.earnedPointsInt ?? result.earnedLoyaltyPoints;
        pointsAvailable =
            loyalty?.availablePoints ?? result.loyalty?.availablePoints ?? 0;

        final synced = await syncTransactionAttachments(
          ref,
          entityType: DocumentAttachmentEntityType.sale.apiValue,
          entityId: result.document.id,
          images: state.attachedImages,
          documents: state.attachedDocuments,
        );

        state = state.copyWith(
          documentId: result.document.id,
          items: bindSaleServerLineIds(state.items, result.document.lines),
          attachedImages: synced?.images ?? state.attachedImages,
          attachedDocuments: synced?.documents ?? state.attachedDocuments,
          isSaving: false,
          isDirty: false,
        );

        if (partyId != null && partyId.isNotEmpty && loyalty != null) {
          await _applyLoyaltyAfterSale(partyId: partyId, loyalty: loyalty);
        }

        // ignore: unawaited_futures
        WhatsAppAutoNotify.afterSaleFinalize(
          ref,
          documentId: result.document.id,
        );

        await applyUpdateSalePriceFromTransaction(
          ref,
          lines: saleTxnPricesFromSaleLines(linesForCatalogPrice),
        );
      } else {
        final calculateTaxOnMrp =
            _itemSettings.vyapar.mrpEnabled &&
            _itemSettings.itemWiseTax &&
            _itemSettings.calculateTaxBasedOnMrp;
        final document = await service.saveDraft(
          state,
          itemNameToId: _itemNameToId(),
          calculateTaxBasedOnMrp: calculateTaxOnMrp,
        );
        final synced = await syncTransactionAttachments(
          ref,
          entityType: DocumentAttachmentEntityType.sale.apiValue,
          entityId: document.id,
          images: state.attachedImages,
          documents: state.attachedDocuments,
        );
        state = state.copyWith(
          documentId: document.id,
          items: bindSaleServerLineIds(state.items, document.lines),
          attachedImages: synced?.images ?? state.attachedImages,
          attachedDocuments: synced?.documents ?? state.attachedDocuments,
          isSaving: false,
          isDirty: false,
        );
      }

      await _refreshAfterSaleMutation();
      if (finalize && loyaltyPointsUsedForExpense > 0) {
        refreshAfterExpense(
          ref,
          context: (partyId: state.partyId, itemIds: const []),
        );
      }
      if (state.attachedSaleOrderIds.isNotEmpty) {
        ref.invalidate(saleOrdersProvider);
      }
      ref.invalidateSelf();
      return AddSaleSaveResult(
        earnedLoyaltyPoints: earnedLoyaltyPoints,
        pointsAvailable: pointsAvailable,
      );
    } catch (error) {
      final message = SalesErrorMapper.messageFor(error);
      state = state.copyWith(isSaving: false, saveError: message);
      return AddSaleSaveResult(error: message);
    }
  }
}

@riverpod
double addSaleSubtotal(Ref ref, {String sessionKey = 'default'}) {
  final form = ref.watch(addSaleFormProvider(sessionKey: sessionKey));
  return form.subtotal;
}

@riverpod
double addSaleTotalTax(Ref ref, {String sessionKey = 'default'}) {
  final form = ref.watch(addSaleFormProvider(sessionKey: sessionKey));
  final settings = ref.watch(saleTransactionTotalsSettingsProvider);
  return computeSaleInvoiceTotals(form: form, settings: settings).totalTax;
}

@riverpod
double addSaleGrandTotal(Ref ref, {String sessionKey = 'default'}) {
  final form = ref.watch(addSaleFormProvider(sessionKey: sessionKey));
  final settings = ref.watch(saleTransactionTotalsSettingsProvider);
  final totals = computeSaleInvoiceTotals(form: form, settings: settings);
  return (totals.grandTotal - form.loyaltyDiscount).clamp(0, double.infinity);
}
