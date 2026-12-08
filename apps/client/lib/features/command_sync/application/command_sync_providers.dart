import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:billing_baba/features/command_sync/application/command_ack_applier.dart';
import 'package:billing_baba/features/command_sync/application/command_aware_sync_engine.dart';
import 'package:billing_baba/features/command_sync/application/command_sync_runner.dart';
import 'package:billing_baba/features/documents/data/local_document_number_service.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/inventory/data/stock_batch_local_data_source.dart';
import 'package:billing_baba/features/sales/data/sale_batch_allocator.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:billing_baba/features/inventory/data/inventory_document_stock_applier.dart';
import 'package:billing_baba/features/inventory/data/inventory_stock_local_data_source.dart';
import 'package:billing_baba/features/purchases/data/purchase_bill_command_repository.dart';
import 'package:billing_baba/features/purchases/data/purchase_local_data_source.dart';
import 'package:billing_baba/features/purchases/data/purchase_return_command_repository.dart';
import 'package:billing_baba/features/purchases/data/purchase_sync_status.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/data/sales_invoice_command_repository.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/data/sales_return_command_repository.dart';
import 'package:billing_baba/features/sales/data/sales_sync_status.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final localDocumentNumberServiceProvider = Provider<LocalDocumentNumberService>(
  (ref) {
    return LocalDocumentNumberService(ref.watch(appDatabaseProvider));
  },
);

Future<SaleInvoiceSettings?> _loadTransactionSettingsForBusiness(
  Ref ref,
  String businessId,
) async {
  final trimmed = businessId.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  final repository = await ref.read(
    saleInvoiceSettingsRepositoryProvider.future,
  );
  return repository.load(firmId: trimmed);
}

InventoryDocumentStockApplier _stockApplier(Ref ref) {
  final db = ref.watch(appDatabaseProvider);
  return InventoryDocumentStockApplier(
    stockLocal: InventoryStockLocalDataSource(db),
    salesLocal: SalesLocalDataSource(db),
    purchaseLocal: PurchaseLocalDataSource(db),
    godowns: GodownLocalSource(db),
  );
}

SaleBatchAllocator _batchAllocator(Ref ref) {
  final db = ref.watch(appDatabaseProvider);
  return SaleBatchAllocator(
    batches: StockBatchLocalDataSource(db),
    sales: SalesLocalDataSource(db),
    godowns: GodownLocalSource(db),
    enabled: () async => (await ref.read(expiryTrackingProvider.future)).enabled,
  );
}

final salesInvoiceCommandRepositoryProvider =
    FutureProvider<SalesInvoiceCommandRepository>((ref) async {
      final storage = await ref.watch(storageServiceProvider.future);
      final db = ref.watch(appDatabaseProvider);
      return SalesInvoiceCommandRepository(
        local: SalesLocalDataSource(db),
        syncQueue: ref.watch(syncQueueProvider),
        numbering: ref.watch(localDocumentNumberServiceProvider),
        businessIdReader: () =>
            storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
        settingsReader: () => _loadTransactionSettingsForBusiness(
          ref,
          storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
        ),
        deviceIdReader: () => storage.read(StorageKeys.syncDeviceId),
        stockApplier: _stockApplier(ref),
        batchAllocator: _batchAllocator(ref),
      );
    });

final purchaseBillCommandRepositoryProvider =
    FutureProvider<PurchaseBillCommandRepository>((ref) async {
      final storage = await ref.watch(storageServiceProvider.future);
      final db = ref.watch(appDatabaseProvider);
      return PurchaseBillCommandRepository(
        local: PurchaseLocalDataSource(db),
        syncQueue: ref.watch(syncQueueProvider),
        numbering: ref.watch(localDocumentNumberServiceProvider),
        businessIdReader: () =>
            storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
        settingsReader: () => _loadTransactionSettingsForBusiness(
          ref,
          storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
        ),
        deviceIdReader: () => storage.read(StorageKeys.syncDeviceId),
        stockApplier: _stockApplier(ref),
      );
    });

final salesReturnCommandRepositoryProvider =
    FutureProvider<SalesReturnCommandRepository>((ref) async {
      final storage = await ref.watch(storageServiceProvider.future);
      final db = ref.watch(appDatabaseProvider);
      return SalesReturnCommandRepository(
        local: SalesLocalDataSource(db),
        syncQueue: ref.watch(syncQueueProvider),
        numbering: ref.watch(localDocumentNumberServiceProvider),
        businessIdReader: () =>
            storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
        settingsReader: () => _loadTransactionSettingsForBusiness(
          ref,
          storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
        ),
        deviceIdReader: () => storage.read(StorageKeys.syncDeviceId),
        stockApplier: _stockApplier(ref),
        batchAllocator: _batchAllocator(ref),
      );
    });

final purchaseReturnCommandRepositoryProvider =
    FutureProvider<PurchaseReturnCommandRepository>((ref) async {
      final storage = await ref.watch(storageServiceProvider.future);
      final db = ref.watch(appDatabaseProvider);
      return PurchaseReturnCommandRepository(
        local: PurchaseLocalDataSource(db),
        syncQueue: ref.watch(syncQueueProvider),
        numbering: ref.watch(localDocumentNumberServiceProvider),
        businessIdReader: () =>
            storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
        settingsReader: () => _loadTransactionSettingsForBusiness(
          ref,
          storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
        ),
        deviceIdReader: () => storage.read(StorageKeys.syncDeviceId),
        stockApplier: _stockApplier(ref),
      );
    });

final commandSyncRunnerProvider = FutureProvider<CommandSyncRunner>((
  ref,
) async {
  final api = await ref.watch(syncApiProvider.future);
  final storage = await ref.watch(storageServiceProvider.future);
  final identity = await ref.watch(syncDeviceIdentityProvider.future);
  final db = ref.watch(appDatabaseProvider);
  final salesRecovery = SalesSyncRecovery(
    salesLocal: SalesLocalDataSource(db),
    syncQueue: ref.watch(syncQueueProvider),
  );
  final purchaseRecovery = PurchaseSyncRecovery(
    purchaseLocal: PurchaseLocalDataSource(db),
    syncQueue: ref.watch(syncQueueProvider),
  );
  return CommandSyncRunner(
    api: api,
    queue: ref.watch(syncQueueProvider),
    identity: identity,
    ackApplier: CommandAckApplier(db: db),
    storage: storage,
    onCommandConflict: (job, code) async {
      if (code == 'DOCUMENT_ALREADY_FINALIZED' &&
          job.entityType == 'sales_documents' &&
          job.entityId != null) {
        await salesRecovery.reconcileFinalizeConflict(job.entityId!);
      }
      if (code == 'DOCUMENT_ALREADY_FINALIZED' &&
          job.entityType == 'purchase_documents' &&
          job.entityId != null) {
        await purchaseRecovery.reconcileFinalizeConflict(job.entityId!);
      }
    },
  );
});

final commandAwareSyncEngineProvider = FutureProvider<CommandAwareSyncEngine>((
  ref,
) async {
  final engine = await ref.watch(syncEngineProvider.future);
  final commandRunner = await ref.watch(commandSyncRunnerProvider.future);
  final aware = CommandAwareSyncEngine(
    engine: engine,
    commandRunner: commandRunner,
  );
  aware.attachToRowSync();
  return aware;
});
