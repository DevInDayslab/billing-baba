import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/providers/data_refresh.dart';
import 'package:billing_baba/features/inventory/application/update_sale_price_from_transaction.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/utils/walk_in_party.dart';
import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/application/pos_return_cart_sync.dart';
import 'package:billing_baba/features/pos/application/pos_return_service.dart';
import 'package:billing_baba/features/pos/application/pos_tax_calculator.dart';
import 'package:billing_baba/features/pos/application/pos_sale_mapper.dart';
import 'package:billing_baba/features/pos/application/pos_sale_service.dart';
import 'package:billing_baba/features/pos/application/pos_session_service.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/payment_entry.dart';
import 'package:billing_baba/features/pos/models/pos_sale.dart';
import 'package:billing_baba/features/pos/models/return_item.dart';
import 'package:billing_baba/features/pos/pos_constants.dart';
import 'package:billing_baba/features/sale_screen/application/return_source_invoices_provider.dart';
import 'package:billing_baba/features/sale_screen/application/sale_return_party_resolver.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sales/application/estimate_quotation_provider.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/application/sale_invoices_provider.dart';
import 'package:billing_baba/features/sales/application/sale_orders_provider.dart';
import 'package:billing_baba/features/sales/application/sales_documents_list_provider.dart';
import 'package:billing_baba/features/sales/application/sales_service.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:collection/collection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'sale_screen_checkout_service.g.dart';

class SaleScreenCheckoutResult {
  const SaleScreenCheckoutResult({
    required this.orderType,
    required this.docNumber,
    this.documentId,
    this.posSale,
  });

  final SaleScreenOrderType orderType;
  final String docNumber;
  final String? documentId;
  final PosSale? posSale;

  String get successMessage => orderType.successMessage(docNumber);
}

class SaleScreenCheckoutException implements Exception {
  const SaleScreenCheckoutException(this.message);

  final String message;

  @override
  String toString() => message;
}

@Riverpod(keepAlive: true)
Future<SaleScreenCheckoutService> saleScreenCheckoutService(Ref ref) async {
  final posSaleService = await ref.watch(posSaleServiceProvider.future);
  final sessionService = await ref.watch(posSessionServiceProvider.future);
  final salesService = await ref.watch(salesServiceProvider.future);
  return SaleScreenCheckoutService(
    ref: ref,
    posSaleService: posSaleService,
    sessionService: sessionService,
    salesService: salesService,
  );
}

class SaleScreenCheckoutService {
  SaleScreenCheckoutService({
    required this.ref,
    required PosSaleService posSaleService,
    required PosSessionService sessionService,
    required SalesService salesService,
  }) : _posSaleService = posSaleService,
       _sessionService = sessionService,
       _salesService = salesService;

  final Ref ref;
  final PosSaleService _posSaleService;
  final PosSessionService _sessionService;
  final SalesService _salesService;

  Future<SaleScreenCheckoutResult> complete({
    required PosCartState cart,
    required String businessId,
    String? customerName,
  }) async {
    if (cart.items.isEmpty) {
      throw const SaleScreenCheckoutException('Add at least one item');
    }

    final orderType = cart.orderType;
    final partyId = await _resolvePartyId(cart);
    _validateParty(orderType, partyId, cart);

    final itemNameToId = {
      for (final item in cart.items) item.item.name: item.item.id,
    };

    if (orderType == SaleScreenOrderType.saleReturn) {
      return _completeSaleReturn(
        cart: cart,
        businessId: businessId,
        partyId: resolveReturnCheckoutPartyId(
          businessId: businessId,
          cart: cart,
          sourceDocumentPartyId: null,
        ),
        customerName: customerName ?? cart.customerName,
      );
    }

    if (orderType == SaleScreenOrderType.pos) {
      final useSystemDocumentDateTime = !ref.read(
        saleEditTransactionDateAndTimeEnabledProvider,
      );
      final sale = await _posSaleService.completeSale(
        businessId: businessId,
        cart: cart,
        partyId: partyId,
        customerName: customerName ?? cart.customerName,
        useSystemDocumentDateTime: useSystemDocumentDateTime,
      );
      await _refreshAfterSuccess(
        orderType: orderType,
        partyId: sale.partyId,
        itemIds: cart.items.map((item) => item.item.id).toList(),
      );
      return SaleScreenCheckoutResult(
        orderType: orderType,
        docNumber: sale.docNumber,
        documentId: sale.id,
        posSale: sale,
      );
    }

    final session = await _sessionService.getOrOpenSession();
    final useSystemDocumentDateTime = !ref.read(
      saleEditTransactionDateAndTimeEnabledProvider,
    );
    final draftInput = mapPosCartToDraftInput(
      cart: cart,
      posSessionId: session.id,
      partyId: partyId,
      useSystemDocumentDateTime: useSystemDocumentDateTime,
    );

    final godownId = await GodownLocalSource(
      ref.read(appDatabaseProvider),
    ).getDefaultGodownId(businessId);

    SalesDocumentDto document;
    if (orderType.usesCommandSyncFinalize) {
      final paymentLines = mapPosPaymentsToFinalizeCommands(
        payments: cart.payments,
        totalPayable: cart.totalPayable,
      );
      document = await _salesService.finalizeDocumentDraft(
        draftInput,
        itemNameToId: itemNameToId,
        godownId: godownId,
        payment: paymentLines != null && paymentLines.length == 1
            ? paymentLines.first
            : null,
        payments: paymentLines != null && paymentLines.length > 1
            ? paymentLines
            : null,
      );
    } else {
      document = await _salesService.finalizeDocumentDraft(
        draftInput,
        itemNameToId: itemNameToId,
        godownId: godownId,
      );
    }

    final docNumber = document.documentNumber ?? document.id;

    final updatesCatalogSalePrice =
        orderType == SaleScreenOrderType.taxInvoice ||
        orderType == SaleScreenOrderType.billOfSupply ||
        orderType == SaleScreenOrderType.pos;
    if (updatesCatalogSalePrice) {
      await applyUpdateSalePriceFromTransaction(
        ref,
        lines: [
          for (final row in cart.items)
            (
              itemId: row.item.id,
              pricePerUnit: row.unitPrice,
              priceIsTaxInclusive: false,
            ),
        ],
      );
    }

    await _refreshAfterSuccess(
      orderType: orderType,
      partyId: partyId,
      itemIds: cart.items.map((item) => item.item.id).toList(),
    );

    return SaleScreenCheckoutResult(
      orderType: orderType,
      docNumber: docNumber,
      documentId: document.id,
    );
  }

  Future<SaleScreenCheckoutResult> _completeSaleReturn({
    required PosCartState cart,
    required String businessId,
    required String? partyId,
    required String? customerName,
  }) async {
    final groups = _returnGroupsFromCart(cart);
    if (groups.isEmpty) {
      throw const SaleScreenCheckoutException(
        'Select at least one item to return',
      );
    }

    final local = SalesLocalDataSource(ref.read(appDatabaseProvider));
    final returnService = await ref.read(posReturnServiceProvider.future);
    final defaultGodownId = await GodownLocalSource(
      ref.read(appDatabaseProvider),
    ).getDefaultGodownId(businessId);
    final cartPayable = cart.totalPayable;

    final completed = <PosSale>[];
    for (final group in groups) {
      var sourceDoc = cart.returnSourceDocumentsById[group.sourceDocumentId];
      sourceDoc ??= await local.getDocument(group.sourceDocumentId);
      sourceDoc ??= await ref.read(
        returnSourceDocumentProvider(documentId: group.sourceDocumentId).future,
      );
      if (sourceDoc == null) {
        throw const SaleScreenCheckoutException('Original invoice not found');
      }

      final resolvedPartyId = resolveReturnCheckoutPartyId(
        businessId: businessId,
        cart: cart,
        sourceDocumentPartyId: sourceDoc.partyId,
      );
      final displayCustomer = customerName ?? cart.customerName;
      final resolvedCustomerName = isWalkInCartCustomerName(displayCustomer)
          ? PosConstants.walkInCustomerLabel
          : displayCustomer;

      final groupPayable = group.returnItems.fold<double>(
        0,
        (sum, item) => sum + item.refundTotal,
      );
      final payments = _scaledReturnPayments(
        cart.payments,
        groupAmount: groupPayable,
        cartTotalPayable: cartPayable,
      );

      final godownId =
          await local.getDocumentGodownId(group.sourceDocumentId) ??
          defaultGodownId;

      final returnSale = await returnService.processReturnFromDocument(
        originalDocumentId: sourceDoc.id,
        originalDocNumber: sourceDoc.documentNumber ?? sourceDoc.id,
        partyId: resolvedPartyId,
        customerName: resolvedCustomerName,
        returnItems: group.returnItems,
        payments: payments,
        isInterState: cart.usesIgst || sourceDocumentUsesIgst(sourceDoc),
        godownId: godownId,
      );
      completed.add(returnSale);
    }

    final resolvedPartyId = resolveReturnCheckoutPartyId(
      businessId: businessId,
      cart: cart,
      sourceDocumentPartyId: null,
    );

    await refreshAfterSaleReturn(
      ref,
      context: (
        partyId: resolvedPartyId,
        itemIds: cart.items.map((item) => item.item.id).toList(),
      ),
    );
    ref.invalidate(salesDocumentsListProvider(salesReturnListScope()));
    ref.invalidate(
      returnSourceInvoicesProvider(
        partyId: resolvedPartyId,
        browseDate: null,
        invoiceSearch: '',
      ),
    );

    final docLabel = completed.length == 1
        ? completed.first.docNumber
        : completed.map((sale) => sale.docNumber).join(', ');
    final lastSale = completed.last;

    return SaleScreenCheckoutResult(
      orderType: SaleScreenOrderType.saleReturn,
      docNumber: docLabel,
      documentId: lastSale.id,
      posSale: lastSale,
    );
  }

  List<_ReturnCheckoutGroup> _returnGroupsFromCart(PosCartState cart) {
    final byDocument = <String, List<ReturnItem>>{};
    for (final item in cart.items) {
      final sourceId =
          item.returnSourceDocumentId ?? cart.returnSourceDocumentId;
      if (sourceId == null || sourceId.isEmpty) continue;
      byDocument
          .putIfAbsent(sourceId, () => [])
          .add(_returnItemFromCartLine(item, cart.taxSettings));
    }
    return [
      for (final entry in byDocument.entries)
        _ReturnCheckoutGroup(
          sourceDocumentId: entry.key,
          returnItems: entry.value,
        ),
    ];
  }

  ReturnItem _returnItemFromCartLine(CartItem item, PosTaxSettings settings) {
    return ReturnItem(
      itemId: item.item.id,
      name: item.item.name,
      quantity: item.quantity,
      unit: item.item.unit,
      unitPrice: item.unitPrice.toStringAsFixed(4),
      lineTotal: item.lineTotal,
      taxPercent: posLineTaxPercent(item, settings),
      priceIsTaxInclusive: item.priceIsTaxInclusive,
    );
  }

  List<PaymentEntry> _scaledReturnPayments(
    List<PaymentEntry> cartPayments, {
    required double groupAmount,
    required double cartTotalPayable,
  }) {
    if (groupAmount <= 0) {
      return [PaymentEntry(mode: PaymentMode.cash, amount: 0)];
    }
    if (cartPayments.isEmpty) {
      return [PaymentEntry(mode: PaymentMode.cash, amount: groupAmount)];
    }
    if (cartTotalPayable <= 0) {
      return [PaymentEntry(mode: PaymentMode.cash, amount: groupAmount)];
    }
    final ratio = groupAmount / cartTotalPayable;
    return [
      for (final payment in cartPayments)
        PaymentEntry(
          mode: payment.mode,
          amount: payment.amount * ratio,
          bankAccountId: payment.bankAccountId,
        ),
    ];
  }

  void _validateParty(
    SaleScreenOrderType orderType,
    String? partyId,
    PosCartState cart,
  ) {
    if (orderType.allowsWalkInParty) return;
    if (partyId != null && partyId.isNotEmpty) return;
    final message = orderType.partyRequiredMessage;
    throw SaleScreenCheckoutException(message ?? 'Party is required');
  }

  Future<String?> _resolvePartyId(PosCartState cart) async {
    final existing = cart.partyId?.trim();
    if (existing != null && existing.isNotEmpty) return existing;

    final name = cart.customerName?.trim();
    if (name == null || name.isEmpty || isWalkInCartCustomerName(name)) {
      return null;
    }

    final parties = await ref.read(partyPickerListProvider.future);
    return parties.firstWhereOrNull((party) => party.name == name)?.id;
  }

  Future<void> _refreshAfterSuccess({
    required SaleScreenOrderType orderType,
    required String? partyId,
    required List<String> itemIds,
  }) async {
    final scope = orderType.listScope;
    if (scope != null) {
      ref.invalidate(salesDocumentsListProvider(scope));
    }
    switch (orderType) {
      case SaleScreenOrderType.estimate:
        ref.invalidate(estimateQuotationsProvider);
      case SaleScreenOrderType.proforma:
        ref.invalidate(salesDocumentsListProvider(proformaListScope()));
      case SaleScreenOrderType.saleOrder:
        ref.invalidate(saleOrdersProvider);
      case SaleScreenOrderType.taxInvoice:
      case SaleScreenOrderType.billOfSupply:
        ref.invalidate(saleInvoicesProvider);
      case SaleScreenOrderType.saleReturn:
        ref.invalidate(salesDocumentsListProvider(salesReturnListScope()));
      case SaleScreenOrderType.pos:
      case SaleScreenOrderType.deliveryChallan:
        break;
    }

    if (orderType == SaleScreenOrderType.saleReturn) {
      await refreshAfterSaleReturn(
        ref,
        context: (partyId: partyId, itemIds: itemIds),
      );
      return;
    }

    await refreshAfterSaleMutation(
      ref,
      context: (partyId: partyId, itemIds: itemIds),
    );
  }
}

class _ReturnCheckoutGroup {
  const _ReturnCheckoutGroup({
    required this.sourceDocumentId,
    required this.returnItems,
  });

  final String sourceDocumentId;
  final List<ReturnItem> returnItems;
}
