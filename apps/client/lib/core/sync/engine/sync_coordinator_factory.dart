import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/sync/engine/device_identity.dart';
import 'package:billing_baba/core/sync/engine/sync_coordinator.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/core/sync/network/sync_api.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/bank_accounts/data/bank_account_sync.dart';
import 'package:billing_baba/features/crm/data/crm_sync.dart';
import 'package:billing_baba/features/inventory/data/brand_sync.dart';
import 'package:billing_baba/features/inventory/data/category_sync.dart';
import 'package:billing_baba/features/inventory/data/godown_sync.dart';
import 'package:billing_baba/features/inventory/data/inventory_stock_local_data_source.dart';
import 'package:billing_baba/features/inventory/data/item_alternative_sync.dart';
import 'package:billing_baba/features/inventory/data/item_bom_sync.dart';
import 'package:billing_baba/features/inventory/data/item_supplier_sync.dart';
import 'package:billing_baba/features/inventory/data/item_sync.dart';
import 'package:billing_baba/features/inventory/data/item_tier_price_sync.dart';
import 'package:billing_baba/features/inventory/data/stock_level_sync.dart';
import 'package:billing_baba/features/inventory/data/unit_conversion_sync.dart';
import 'package:billing_baba/features/inventory/data/unit_sync.dart';
import 'package:billing_baba/features/loans/data/loan_sync.dart';
import 'package:billing_baba/features/other_income/data/other_income_sync.dart';
import 'package:billing_baba/features/parties/data/party_sync.dart';
import 'package:billing_baba/features/purchases/data/expense_sync.dart';
import 'package:billing_baba/features/purchases/data/purchase_document_sync.dart';
import 'package:billing_baba/features/sales/data/sales_document_sync.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_applier.dart';
import 'package:billing_baba/features/settings/data/business_settings_sync.dart';
import 'package:billing_baba/features/settings/data/tax_rate_sync.dart';
import 'package:billing_baba/features/settings/data/withholding_tax_sync.dart';
import 'package:billing_baba/features/tasks/data/todo_sync.dart';

/// Wires every entity applier into a [SyncCoordinator].
///
/// Shared by the app providers and the multi-device end-to-end tests so both
/// run exactly the same sync graph.
SyncCoordinator buildSyncCoordinator({
  required SyncApi api,
  required SyncQueue queue,
  required SyncDeviceIdentity identity,
  required SyncMetadataStore metadata,
  required StorageService storage,
  required AppDatabase db,
}) {
  return SyncCoordinator(
    api: api,
    queue: queue,
    identity: identity,
    metadata: metadata,
    storage: storage,
    database: db,
    categorySync: CategorySync(db),
    brandSync: BrandSync(db),
    partySync: PartySync(db),
    itemSync: ItemSync(db),
    itemSupplierSync: ItemSupplierSync(db),
    itemBomMaterialSync: ItemBomMaterialSync(db),
    itemBomCostSync: ItemBomCostSync(db),
    itemAlternativeSync: ItemAlternativeSync(db),
    itemTierPriceSync: ItemTierPriceSync(db),
    unitConversionSync: UnitConversionSync(db),
    unitSync: UnitSync(db),
    taxRateSync: TaxRateSync(db),
    bankAccountSync: BankAccountSync(db),
    withholdingTaxSectionSync: WithholdingTaxSectionSync(db),
    withholdingTaxEntrySync: WithholdingTaxEntrySync(db),
    taxDepositSync: TaxDepositSync(db),
    godownSync: GodownSync(db),
    businessSettingsSync: BusinessSettingsSync(
      db,
      preferencesApplier: BusinessClientPreferencesApplier(storage),
    ),
    salesDocumentSync: SalesDocumentSync(db),
    purchaseDocumentSync: PurchaseDocumentSync(db),
    leadSync: LeadSync(db),
    leadActivitySync: LeadActivitySync(db),
    contactSync: ContactSync(db),
    contactActivitySync: ContactActivitySync(db),
    dealSync: DealSync(db),
    expenseSync: ExpenseSync(db),
    expenseCategorySync: ExpenseCategorySync(db),
    expenseItemSync: ExpenseItemSync(db),
    otherIncomeSync: OtherIncomeSync(db),
    incomeCategorySync: IncomeCategorySync(db),
    incomeItemSync: IncomeItemSync(db),
    loanAccountSync: LoanAccountSync(db),
    loanTransactionSync: LoanTransactionSync(db),
    stockLevelSync: StockLevelSync(
      InventoryStockLocalDataSource(db),
      metadata,
    ),
    todoSync: TodoSync(db),
  );
}
