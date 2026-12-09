import 'dart:async';

import 'package:billing_baba/features/bank_accounts/application/bank_account_providers.dart';
import 'package:billing_baba/features/dashboard/application/dashboard_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_brands_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_categories_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_godowns_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_units_provider.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/loyalty/application/loyalty_service.dart';
import 'package:billing_baba/features/other_income/application/other_incomes_provider.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_ledger_service.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/purchases/application/expenses_provider.dart';
import 'package:billing_baba/features/purchases/application/payment_out_provider.dart';
import 'package:billing_baba/features/purchases/application/purchase_bills_provider.dart';
import 'package:billing_baba/features/purchases/application/purchase_documents_list_provider.dart';
import 'package:billing_baba/features/purchases/application/purchase_fa_provider.dart';
import 'package:billing_baba/features/reports/application/report_refresh_provider.dart';
import 'package:billing_baba/features/sales/application/delivery_challan_provider.dart';
import 'package:billing_baba/features/sales/application/estimate_quotation_provider.dart';
import 'package:billing_baba/features/sales/application/job_work_orders_provider.dart';
import 'package:billing_baba/features/sales/application/payment_in_provider.dart';
import 'package:billing_baba/features/sales/application/purchase_unit_price_history_provider.dart';
import 'package:billing_baba/features/sales/application/sale_fa_provider.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/application/sale_invoices_provider.dart';
import 'package:billing_baba/features/sales/application/sale_orders_provider.dart';
import 'package:billing_baba/features/sales/application/sale_return_provider.dart';
import 'package:billing_baba/features/sales/application/sale_unit_price_history_provider.dart';
import 'package:billing_baba/features/sales/application/sales_documents_list_provider.dart';
import 'package:billing_baba/features/settings/application/accounting_settings_provider.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:billing_baba/features/settings/application/gst_tax_settings_provider.dart';
import 'package:billing_baba/features/settings/application/party_settings_provider.dart';
import 'package:billing_baba/features/settings/application/invoice_template_provider.dart';
import 'package:billing_baba/features/settings/application/print_settings_provider.dart';
import 'package:billing_baba/features/settings/application/tax_rate_providers.dart';
import 'package:billing_baba/features/settings/application/transaction_message_settings_provider.dart';
import 'package:billing_baba/features/tasks/application/tasks_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void invalidateDashboard(Ref ref) {
  ref.invalidate(dashboardProvider);
}

void invalidatePartyOutstandingIndex(Ref ref) {
  try {
    final service = ref.read(partyLedgerServiceProvider).asData?.value;
    service?.invalidateCache();
  } on Object catch (error, stack) {
    debugPrint('[PartyRefresh] outstanding cache: $error\n$stack');
  }
  ref.invalidate(partyOutstandingIndexProvider);
}

void invalidatePartyBalances(Ref ref) {
  invalidatePartyOutstandingIndex(ref);
  ref.invalidate(partyListProvider);
}

void invalidatePartyTimeline(Ref ref, String partyId) {
  try {
    final service = ref.read(partyLedgerServiceProvider).asData?.value;
    service?.invalidateCache(partyId: partyId);
  } on Object catch (error, stack) {
    debugPrint('[PartyRefresh] timeline cache: $error\n$stack');
  }

  ref
    ..invalidate(partyTimelineProvider(partyId))
    ..invalidate(partyLedgerProvider(partyId))
    ..invalidate(partyProfileProjectionProvider(partyId));
}

void invalidateAllPartyTimelines(Ref ref) {
  // Container-level, same reason as the list helpers above.
  ref.container
    ..invalidate(partyTimelineProvider)
    ..invalidate(partyLedgerProvider)
    ..invalidate(partyProfileProjectionProvider);
}

void invalidatePartyLedger(Ref ref, String partyId) {
  invalidatePartyTimeline(ref, partyId);
}

void _schedulePartyLedgerRefresh(
  Ref ref,
  String partyId,
  List<Future<void>> refreshTasks,
) {
  final timeline = partyTimelineProvider(partyId);
  final ledger = partyLedgerProvider(partyId);
  final projection = partyProfileProjectionProvider(partyId);

  // Auto-dispose providers must not be invalidated then refreshed, and must
  // only be refreshed while a listener still holds them alive.
  if (ref.exists(timeline)) {
    refreshTasks.add(ref.read(timeline.notifier).refresh());
  } else {
    ref.invalidate(timeline);
  }

  if (ref.exists(ledger)) {
    refreshTasks.add(ref.read(ledger.notifier).refresh());
  } else {
    ref.invalidate(ledger);
  }

  if (ref.exists(projection)) {
    refreshTasks.add(ref.read(projection.notifier).refresh());
  } else {
    ref.invalidate(projection);
  }
}

/// Refetches dashboard and party timeline so dependent screens update immediately.
///
/// Inventory refresh is intentionally deferred — it paginates the full catalog and
/// was blocking dashboard/party timeline invalidation for several seconds.
Future<void> _refreshDependentViews(
  Ref ref,
  MutationRefreshContext? context,
) async {
  if (!ref.mounted) return;

  invalidateDashboard(ref);

  final partyId = context?.partyId?.trim();
  final refreshTasks = <Future<void>>[
    ref.read(dashboardProvider.notifier).refresh(),
  ];

  if (partyId != null && partyId.isNotEmpty) {
    _schedulePartyLedgerRefresh(ref, partyId, refreshTasks);
  } else {
    invalidatePartyBalances(ref);
    // The affected party isn't known (e.g. deleting from an item's history or
    // a list row), so refresh every open party ledger/timeline too; otherwise
    // a deleted document stays visible in the ledger until a reload.
    invalidateAllPartyTimelines(ref);
  }

  await Future.wait(refreshTasks);
  if (!ref.mounted) return;
}

void _refreshStockContextInBackground(
  Ref ref,
  MutationRefreshContext? context,
) {
  unawaited(() async {
    if (!ref.mounted) return;
    await _refreshStockContext(ref, context);
  }());
}

// These helpers are shared by every list notifier, including the notifier
// whose own provider is being invalidated (e.g. SaleInvoices.deleteInvoice).
// `ref.invalidate` asserts "A provider cannot depend on itself" in debug
// builds for that case, so go through the container, which is a plain
// invalidation and safe for the calling provider too.
void invalidatePurchaseFaLists(Ref ref) {
  ref.container.invalidate(purchaseFaProvider);
}

void invalidateJobWorkLists(Ref ref) {
  ref.container.invalidate(jobWorkOrdersListProvider);
}

void invalidateSaleLists(Ref ref) {
  ref.container
    ..invalidate(saleInvoicesProvider)
    ..invalidate(saleOrdersProvider)
    ..invalidate(saleReturnsProvider)
    ..invalidate(estimateQuotationsProvider)
    ..invalidate(deliveryChallansProvider)
    ..invalidate(salesDocumentsListProvider(saleOrderListScope()))
    ..invalidate(salesDocumentsListProvider(deliveryChallanListScope()))
    ..invalidate(salesDocumentsListProvider(salesReturnListScope()))
    ..invalidate(salesDocumentsListProvider(estimateListScope()))
    ..invalidate(salesDocumentsListProvider(proformaListScope()));
}

void invalidateSaleFaLists(Ref ref) {
  ref.container.invalidate(saleFaProvider);
}

void invalidatePurchaseLists(Ref ref) {
  ref.container
    ..invalidate(purchaseBillsProvider)
    ..invalidate(purchaseDocumentsListProvider(purchaseBillListScope()))
    ..invalidate(purchaseDocumentsListProvider(purchaseOrderListScope()))
    ..invalidate(purchaseDocumentsListProvider(purchaseReturnListScope()));
}

void invalidatePaymentInLists(Ref ref) {
  ref.container.invalidate(paymentInRecordsProvider);
}

void invalidatePaymentOutLists(Ref ref) {
  ref.container.invalidate(paymentOutRecordsProvider);
}

void invalidateExpenseLists(Ref ref) {
  ref.container
    ..invalidate(expenseCategoriesProvider)
    ..invalidate(expenseCatalogItemsProvider)
    ..invalidate(expenseItemsProvider)
    ..invalidate(expenseTransactionsProvider);
}

void invalidateInventoryLists(Ref ref) {
  ref.container.invalidate(inventoryItemsProvider);
}

void invalidateItemStock(Ref ref, Iterable<String> itemIds) {
  for (final itemId in itemIds) {
    invalidateItemCaches(ref, itemId);
  }
}

void invalidateReports(Ref ref) {
  bumpReportDataEpoch(ref);
}

typedef MutationRefreshContext = ({
  String? partyId,
  Iterable<String> itemIds,
});

void _refreshPartyContext(Ref ref, MutationRefreshContext? context) {
  final partyId = context?.partyId;
  invalidatePartyBalances(ref);
  if (partyId != null && partyId.isNotEmpty) {
    invalidatePartyTimeline(ref, partyId);
  }
}

/// Refetches the master item list without invalidating first.
///
/// Invalidating before [InventoryItems.refresh] races with [InventoryItems.build]
/// and can overwrite fresh stock with stale list data.
Future<void> refreshInventoryLists(Ref ref) {
  // Container read: the caller may be InventoryItems itself.
  return ref.container.read(inventoryItemsProvider.notifier).refresh();
}

Future<void> _refreshStockContext(
  Ref ref,
  MutationRefreshContext? context,
) async {
  await refreshInventoryLists(ref);
  if (!ref.mounted) return;

  final itemIds = context?.itemIds;
  if (itemIds != null && itemIds.isNotEmpty) {
    invalidateItemStock(ref, itemIds);
  }
}

void invalidateSyncedSettingsProviders(Ref ref) {
  ref.invalidate(generalSettingsProvider);
  ref.invalidate(partySettingsProvider);
  ref.invalidate(accountingSettingsProvider);
  ref.invalidate(gstTaxSettingsProvider);
  ref.invalidate(itemSettingsProvider);
  ref.invalidate(saleInvoiceSettingsProvider);
  ref.invalidate(printSettingsProvider);
  ref.invalidate(invoiceTemplateProvider);
  ref.invalidate(transactionMessageSettingsProvider);
}

/// After a remote pull writes SQLite on this device.
///
/// KeepAlive lists do not watch Drift, so they must be invalidated when
/// another device's changes arrive. Only screens showing [changed] entity
/// types are touched, and invalidation keeps their current rows on screen
/// while reloading. An empty set means "unknown": refresh everything.
void refreshAfterRemotePull(Ref ref, [Set<String> changed = const {}]) {
  if (!ref.mounted) return;
  bool touched(List<String> prefixes) =>
      changed.isEmpty || changed.any((type) => prefixes.any(type.startsWith));

  final sales = touched(['sales_']);
  final purchases = touched(['purchase_']);
  final parties = touched(['parties', 'party_']);
  final stock = touched([
    'item',
    'categories',
    'brands',
    'unit_',
    'godowns',
    'stock_levels',
  ]);
  final expenses = touched(['expense']);
  final money = sales || purchases || parties || expenses;

  if (touched(['business_settings'])) invalidateSyncedSettingsProviders(ref);
  if (sales) {
    bumpSaleUnitPriceHistoryCache(ref);
    invalidateSaleLists(ref);
    invalidatePaymentInLists(ref);
  }
  if (purchases) {
    bumpPurchaseUnitPriceHistoryCache(ref);
    invalidatePurchaseLists(ref);
    invalidatePaymentOutLists(ref);
  }
  if (expenses) invalidateExpenseLists(ref);
  if (touched(['other_income', 'income_'])) {
    ref
      ..invalidate(incomeCategoriesProvider)
      ..invalidate(incomeCatalogItemsProvider)
      ..invalidate(otherIncomeTransactionsProvider);
  }
  if (parties || sales || purchases) {
    invalidatePartyOutstandingIndex(ref);
    // Sync writes party masters directly into Drift. Refresh the cached
    // Riverpod list so mobile screens show updated customer names and fields.
    ref.invalidate(partyListProvider);
  }
  if (stock) {
    ref
      ..invalidate(inventoryCategoriesProvider)
      ..invalidate(inventoryBrandsProvider)
      ..invalidate(inventoryUnitsProvider)
      ..invalidate(inventoryGodownsProvider);
    // Keeps the pages already scrolled to, unlike invalidating the list.
    if (ref.exists(inventoryItemsProvider)) {
      unawaited(ref.read(inventoryItemsProvider.notifier).reloadQuietly());
    }
  }
  if (touched(['tax_rates'])) ref.invalidate(taxRatesProvider);
  if (touched(['todos'])) ref.invalidate(tasksProvider);
  if (money || stock || touched(['other_income', 'loan_', 'bank_accounts'])) {
    invalidateReports(ref);
    invalidateDashboard(ref);
    ref.invalidate(bankAccountBalancesProvider);
  }
}

/// After sale invoice create/edit/delete/finalize or sale return.
Future<void> refreshAfterSaleMutation(
  Ref ref, {
  MutationRefreshContext? context,
}) async {
  if (!ref.mounted) return;
  bumpSaleUnitPriceHistoryCache(ref);
  invalidateSaleLists(ref);
  invalidatePaymentInLists(ref);
  invalidateReports(ref);
  await _refreshDependentViews(ref, context);
  if (!ref.mounted) return;
  _refreshStockContextInBackground(ref, context);
}

/// After purchase bill create/edit/delete.
Future<void> refreshAfterPurchaseMutation(
  Ref ref, {
  MutationRefreshContext? context,
}) async {
  if (!ref.mounted) return;
  bumpPurchaseUnitPriceHistoryCache(ref);
  invalidatePurchaseLists(ref);
  invalidatePaymentOutLists(ref);
  invalidateReports(ref);
  await _refreshDependentViews(ref, context);
  if (!ref.mounted) return;
  _refreshStockContextInBackground(ref, context);
}

/// After payment in create/edit/delete.
void refreshAfterPaymentIn(
  Ref ref, {
  MutationRefreshContext? context,
}) {
  invalidatePaymentInLists(ref);
  invalidateSaleLists(ref);
  invalidateDashboard(ref);
  _refreshPartyContext(ref, context);
}

/// After payment out create/edit/delete.
void refreshAfterPaymentOut(
  Ref ref, {
  MutationRefreshContext? context,
}) {
  invalidatePaymentOutLists(ref);
  invalidatePurchaseLists(ref);
  invalidateDashboard(ref);
  _refreshPartyContext(ref, context);
}

/// After expense create/edit/delete.
void refreshAfterExpense(
  Ref ref, {
  MutationRefreshContext? context,
}) {
  invalidateExpenseLists(ref);
  invalidateDashboard(ref);
  invalidateReports(ref);
  _refreshPartyContext(ref, context);
}

/// After sale return / credit note affecting receivables.
Future<void> refreshAfterSaleReturn(
  Ref ref, {
  MutationRefreshContext? context,
}) async {
  if (!ref.mounted) return;
  invalidateSaleLists(ref);
  await _refreshDependentViews(ref, context);
  if (!ref.mounted) return;
  _refreshStockContextInBackground(ref, context);
}

/// After purchase return / debit note.
Future<void> refreshAfterPurchaseReturn(
  Ref ref, {
  MutationRefreshContext? context,
}) async {
  if (!ref.mounted) return;
  invalidatePurchaseLists(ref);
  await _refreshDependentViews(ref, context);
  if (!ref.mounted) return;
  _refreshStockContextInBackground(ref, context);
}

/// After party create/edit.
void refreshAfterPartyMutation(
  Ref ref, {
  bool refreshList = true,
  String? partyId,
}) {
  try {
    invalidatePartyOutstandingIndex(ref);
    final id = partyId?.trim();
    if (id != null && id.isNotEmpty) {
      invalidatePartyTimeline(ref, id);
      ref.invalidate(partyLoyaltyBalanceProvider(id));
    }
    if (refreshList) {
      ref.invalidate(partyListProvider);
    }
    invalidateDashboard(ref);
  } on Object catch (error, stack) {
    debugPrint('[PartyRefresh] after mutation: $error\n$stack');
  }
}

/// After sale fixed-asset create/edit/delete.
void refreshAfterSaleFaMutation(
  Ref ref, {
  MutationRefreshContext? context,
}) {
  invalidateSaleFaLists(ref);
  invalidatePaymentInLists(ref);
  invalidateDashboard(ref);
  _refreshPartyContext(ref, context);
}

/// After purchase fixed-asset create/edit/delete.
void refreshAfterPurchaseFaMutation(
  Ref ref, {
  MutationRefreshContext? context,
}) {
  invalidatePurchaseFaLists(ref);
  invalidatePaymentOutLists(ref);
  invalidateDashboard(ref);
  _refreshPartyContext(ref, context);
}

/// After job work order create/edit/delete.
void refreshAfterJobWorkMutation(
  Ref ref, {
  MutationRefreshContext? context,
}) {
  invalidateJobWorkLists(ref);
  invalidateDashboard(ref);
  _refreshPartyContext(ref, context);
}

/// After item create/edit affecting inventory dashboard widgets.
Future<void> refreshAfterItemMutation(
  Ref ref, {
  MutationRefreshContext? context,
}) async {
  await refreshInventoryLists(ref);
  invalidateDashboard(ref);
  final itemIds = context?.itemIds;
  if (itemIds != null && itemIds.isNotEmpty) {
    invalidateItemStock(ref, itemIds);
  }
}
