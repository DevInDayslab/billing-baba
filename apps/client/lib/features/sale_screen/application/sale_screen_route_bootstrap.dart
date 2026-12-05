import 'package:billing_baba/core/routing/mobile_document_routes.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/data/party_payment_ledger_local_sync.dart';
import 'package:billing_baba/features/pos/application/pos_cart_provider.dart';
import 'package:billing_baba/features/pos/application/pos_items_provider.dart';
import 'package:billing_baba/features/sale_screen/application/pos_cart_from_sales_document.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_create_bootstrap.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_tabs_provider.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sales/application/sales_service.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Thrown when the requested document belongs on a different screen.
class SaleScreenRedirect implements Exception {
  const SaleScreenRedirect(this.route);

  final String route;

  @override
  String toString() => 'SaleScreenRedirect($route)';
}

int? saleScreenTabIndexForEditingDocument(
  WidgetRef ref,
  String documentId,
) {
  final tabs = ref.read(saleScreenTabsProvider).tabs;
  for (var index = 0; index < tabs.length; index++) {
    final cart = ref.read(posCartProvider(sessionKey: tabs[index].sessionKey));
    final editingId = cart.editingDocumentId?.trim();
    if (editingId != null && editingId == documentId) {
      return index;
    }
  }
  return null;
}

/// Loads [documentId] into a sale-screen tab cart for editing.
///
/// If a tab is already editing [documentId], that tab is focused instead of
/// opening a duplicate (and any unsaved edits in it are kept).
Future<void> applySaleScreenEditBootstrap({
  required WidgetRef ref,
  required String documentId,
}) async {
  final normalizedId = documentId.trim();
  if (normalizedId.isEmpty) return;

  final tabsNotifier = ref.read(saleScreenTabsProvider.notifier);
  final existingTabIndex = saleScreenTabIndexForEditingDocument(ref, normalizedId);
  if (existingTabIndex != null) {
    tabsNotifier.selectTab(existingTabIndex);
    return;
  }

  final service = await ref.read(salesServiceProvider.future);
  final document = await service.getSalesDocument(normalizedId);

  // Payments mirrored into local sales documents are not editable here; send
  // them to the Payment In screen instead of failing to hydrate a cart.
  if (document.documentType ==
      PartyPaymentLedgerLocalSync.paymentInDocumentType) {
    throw SaleScreenRedirect(
      MobileDocumentRoutes.addPaymentIn(paymentId: documentId),
    );
  }

  final parties = await ref.read(partyPickerListProvider.future);
  final partyName = document.partyId == null
      ? null
      : parties
            .where((party) => party.id == document.partyId)
            .map((party) => party.name)
            .firstOrNull;

  final catalog = ref.read(posCatalogProvider);
  final posItemsById = {for (final item in catalog) item.id: item};

  final hydrated = hydratePosCartFromSalesDocument(
    document: document,
    posItemsById: posItemsById,
    partyName: partyName,
  );

  var sessionKey = ref.read(saleScreenTabsProvider).activeTab.sessionKey;
  final cart = ref.read(posCartProvider(sessionKey: sessionKey));

  if (cart.items.isNotEmpty || cart.isEditingExistingDocument) {
    if (tabsNotifier.canAddTab) {
      tabsNotifier.addTab();
      sessionKey = ref.read(saleScreenTabsProvider).activeTab.sessionKey;
    } else {
      ref.read(posCartProvider(sessionKey: sessionKey).notifier).clearCart();
    }
  }

  ref
      .read(posCartProvider(sessionKey: sessionKey).notifier)
      .applyHydratedState(
        hydrated,
      );
}

/// Handles `/sale-screen` query params for create and edit deep links.
Future<void> handleSaleScreenRouteQuery({
  required WidgetRef ref,
  required Map<String, String> queryParameters,
}) async {
  final documentId = queryParameters['documentId']?.trim();
  if (documentId != null && documentId.isNotEmpty) {
    await applySaleScreenEditBootstrap(ref: ref, documentId: documentId);
    return;
  }

  final orderTypeKey = queryParameters['orderType'];
  if (orderTypeKey == null || orderTypeKey.isEmpty) return;

  applySaleScreenCreateBootstrap(
    ref: ref,
    orderType: SaleScreenOrderType.fromStorageKey(orderTypeKey),
    partyId: queryParameters['partyId'],
    partyName: queryParameters['partyName'],
  );
}
