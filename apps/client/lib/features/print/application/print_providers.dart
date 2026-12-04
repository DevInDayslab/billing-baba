import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/generated_documents/application/generated_document_providers.dart';
import 'package:billing_baba/features/inventory/data/category_local_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_local_data_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_movement_projector.dart';
import 'package:billing_baba/features/inventory/data/inventory_remote_data_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_repository.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_stock_local_data_source.dart';
import 'package:billing_baba/features/inventory/data/item_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_location_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_master_repository.dart';
import 'package:billing_baba/features/parties/data/party_local_source.dart';
import 'package:billing_baba/features/parties/data/party_master_repository.dart';
import 'package:billing_baba/features/parties/data/party_repository.dart';
import 'package:billing_baba/features/print/application/print_data_service.dart';
import 'package:billing_baba/features/print/application/print_output_service.dart';
import 'package:billing_baba/features/print/application/print_service.dart';
import 'package:billing_baba/features/print/data/print_remote_data_source.dart';
import 'package:billing_baba/features/print/data/print_repository.dart';
import 'package:billing_baba/features/print/models/print_request.dart';
import 'package:billing_baba/features/print/models/printable_document.dart';
import 'package:billing_baba/features/print/templates/template_registry.dart';
import 'package:billing_baba/features/purchases/data/expense_remote_data_source.dart';
import 'package:billing_baba/features/purchases/data/expense_repository.dart';
import 'package:billing_baba/features/purchases/data/purchase_fa_remote_data_source.dart';
import 'package:billing_baba/features/purchases/data/purchase_fa_repository.dart';
import 'package:billing_baba/features/purchases/data/purchase_local_data_source.dart';
import 'package:billing_baba/features/purchases/data/purchase_remote_data_source.dart';
import 'package:billing_baba/features/purchases/data/purchase_repository.dart';
import 'package:billing_baba/features/sales/data/job_work_remote_data_source.dart';
import 'package:billing_baba/features/sales/data/job_work_repository.dart';
import 'package:billing_baba/features/sales/data/sale_fa_remote_data_source.dart';
import 'package:billing_baba/features/sales/data/sale_fa_repository.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/data/sales_remote_data_source.dart';
import 'package:billing_baba/features/sales/data/sales_repository.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:billing_baba/features/settings/application/invoice_template_provider.dart';
import 'package:billing_baba/features/settings/application/print_settings_provider.dart';
import 'package:billing_baba/features/settings/models/general_settings.dart';
import 'package:billing_baba/shared/business/business_amount_format.dart';
import 'package:billing_baba/shared/image/image_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'print_providers.g.dart';

@Riverpod(keepAlive: true)
Future<PrintRepository> printRepository(Ref ref) async {
  final api = await ref.watch(apiClientProvider.future);
  return PrintRepository(
    remote: PrintRemoteDataSource(api.dio),
  );
}

@Riverpod(keepAlive: true)
Future<PrintDataService> printDataService(Ref ref) async {
  final api = await ref.watch(apiClientProvider.future);
  final businessService = await ref.watch(businessServiceProvider.future);
  final printRepository = await ref.watch(printRepositoryProvider.future);
  final imageService = ref.watch(imageServiceProvider);
  final storage = await ref.watch(storageServiceProvider.future);
  final db = ref.watch(appDatabaseProvider);
  final queue = ref.watch(syncQueueProvider);
  String? deviceId;
  try {
    final identity = await ref.watch(syncDeviceIdentityProvider.future);
    deviceId = await identity.deviceId();
  } on Object {
    deviceId = null;
  }
  final generalSettings =
      ref.watch(generalSettingsProvider).value ?? GeneralSettings.defaults();
  final currencyCode = ref.watch(businessCurrencyCodeProvider);
  final amountFormatter = businessAmountNumberFormat(
    currencyCode: currencyCode,
    decimalPlaces: generalSettings.amountDecimalPlaces,
  );
  final remote = InventoryRemoteDataSource(api.dio);
  String businessIdReader() =>
      storage.read(StorageKeys.lastOpenedBusinessId) ?? '';

  return PrintDataService(
    salesRepository: SalesRepository(
      remote: SalesRemoteDataSource(api.dio),
      local: SalesLocalDataSource(db),
    ),
    purchaseRepository: PurchaseRepository(
      remote: PurchaseRemoteDataSource(api.dio),
      local: PurchaseLocalDataSource(db),
    ),
    inventoryRepository: InventoryRepository(
      remote: remote,
      local: DriftInventoryLocalDataSource(CategoryLocalSource(db)),
      syncQueue: queue,
      businessIdReader: businessIdReader,
      deviceIdReader: () => deviceId,
      stockLocal: InventoryStockLocalDataSource(db),
      movementProjector: InventoryMovementProjector(db),
      items: ItemMasterRepository(
        local: ItemLocalSource(db),
        syncQueue: queue,
        remote: remote,
        businessIdReader: businessIdReader,
        deviceIdReader: () => deviceId,
        stockLocal: InventoryStockLocalDataSource(db),
        godowns: GodownLocalSource(db),
        itemLocations: ItemLocationLocalSource(db),
      ),
    ),
    printRepository: printRepository,
    businessService: businessService,
    partyMasterRepository: PartyMasterRepository(
      local: PartyLocalSource(db),
      syncQueue: queue,
      remote: PartyRepository(api.dio),
      businessIdReader: businessIdReader,
      deviceIdReader: () => deviceId,
    ),
    expenseRepository: ExpenseRepository(
      remote: ExpenseRemoteDataSource(api.dio),
    ),
    purchaseFaRepository: PurchaseFaRepository(
      remote: PurchaseFaRemoteDataSource(api.dio),
    ),
    saleFaRepository: SaleFaRepository(
      remote: SaleFaRemoteDataSource(api.dio),
    ),
    jobWorkRepository: JobWorkRepository(
      remote: JobWorkRemoteDataSource(api.dio),
    ),
    imageService: imageService,
    amountFormatter: amountFormatter,
    showPartyGstinOnDocuments: generalSettings.enableGstinOnParty,
    deliveryChallanPrintAmount:
        generalSettings.deliveryChallanPrintAmountEnabled,
  );
}

@Riverpod(keepAlive: true)
TemplateRegistry templateRegistry(Ref ref) {
  return TemplateRegistry();
}

@Riverpod(keepAlive: true)
PrintOutputService printOutputService(Ref ref) {
  return PrintOutputService();
}

@Riverpod(keepAlive: true)
Future<PrintService> printService(Ref ref) async {
  final dataService = await ref.watch(printDataServiceProvider.future);
  final printSettingsRepository = await ref.watch(
    printSettingsRepositoryProvider.future,
  );
  final generatedDocumentService = await ref.watch(
    generatedDocumentServiceProvider.future,
  );
  final templateRepository = await ref.watch(
    invoiceTemplateRepositoryProvider.future,
  );
  return PrintService(
    loadTemplate: templateRepository.load,
    dataService: dataService,
    outputService: ref.watch(printOutputServiceProvider),
    templateRegistry: ref.watch(templateRegistryProvider),
    printSettingsRepository: printSettingsRepository,
    generatedDocumentService: generatedDocumentService,
  );
}

@riverpod
Future<PrintableDocument> printableDocument(Ref ref, PrintRequest request) {
  return ref
      .watch(printDataServiceProvider.future)
      .then(
        (service) => service.load(request),
      );
}
