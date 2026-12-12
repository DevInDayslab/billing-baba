import 'dart:typed_data';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/network/network_exception_classifier.dart';
import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/inventory/application/inventory_error_mapper.dart';
import 'package:billing_baba/features/inventory/application/inventory_stock_calculator.dart';
import 'package:billing_baba/features/inventory/data/brand_local_source.dart';
import 'package:billing_baba/features/inventory/data/brand_master_repository.dart';
import 'package:billing_baba/features/inventory/data/category_local_source.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/inventory/data/godown_master_repository.dart';
import 'package:billing_baba/features/inventory/data/inventory_document_stock_applier.dart';
import 'package:billing_baba/features/inventory/data/inventory_local_data_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_movement_projector.dart';
import 'package:billing_baba/features/inventory/data/inventory_remote_data_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_repository.dart';
import 'package:billing_baba/features/inventory/data/inventory_stock_local_data_source.dart';
import 'package:billing_baba/features/inventory/data/item_alternative_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_alternative_master_repository.dart';
import 'package:billing_baba/features/inventory/data/item_alternatives_remote_data_source.dart';
import 'package:billing_baba/features/inventory/data/item_bom_cost_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_bom_master_repository.dart';
import 'package:billing_baba/features/inventory/data/item_bom_material_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_location_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_master_repository.dart';
import 'package:billing_baba/features/inventory/data/item_media_repository.dart';
import 'package:billing_baba/features/inventory/data/item_supplier_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_supplier_master_repository.dart';
import 'package:billing_baba/features/inventory/data/item_tier_price_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_tier_price_master_repository.dart';
import 'package:billing_baba/features/inventory/data/unit_conversion_local_source.dart';
import 'package:billing_baba/features/inventory/data/unit_conversion_master_repository.dart';
import 'package:billing_baba/features/inventory/data/unit_local_source.dart';
import 'package:billing_baba/features/inventory/data/unit_master_repository.dart';
import 'package:billing_baba/features/inventory/inventory_constants.dart';
import 'package:billing_baba/features/inventory/application/add_item_form_provider.dart'
    show generateItemCode;
import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/models/brand_model.dart';
import 'package:billing_baba/features/inventory/models/bulk_item_row_draft.dart';
import 'package:billing_baba/features/inventory/models/category_model.dart';
import 'package:billing_baba/features/inventory/models/dto/category_dto.dart';
import 'package:billing_baba/features/inventory/models/dto/item_dto.dart';
import 'package:billing_baba/features/inventory/models/dto/stock_level_dto.dart';
import 'package:billing_baba/features/inventory/models/dto/unit_dto.dart';
import 'package:billing_baba/features/inventory/models/godown_model.dart';
import 'package:billing_baba/features/inventory/models/item_bom_model.dart';
import 'package:billing_baba/features/inventory/models/item_image_model.dart';
import 'package:billing_baba/features/inventory/models/item_location_history_model.dart';
import 'package:billing_baba/features/inventory/models/item_location_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/item_supplier_model.dart';
import 'package:billing_baba/features/inventory/models/mappers/add_item_form_mapper.dart';
import 'package:billing_baba/features/inventory/models/mappers/brand_mapper.dart';
import 'package:billing_baba/features/inventory/models/mappers/category_mapper.dart';
import 'package:billing_baba/features/inventory/models/mappers/godown_mapper.dart';
import 'package:billing_baba/features/inventory/models/mappers/item_bom_mapper.dart';
import 'package:billing_baba/features/inventory/models/mappers/item_image_mapper.dart';
import 'package:billing_baba/features/inventory/models/mappers/item_location_history_mapper.dart';
import 'package:billing_baba/features/inventory/models/mappers/item_location_mapper.dart';
import 'package:billing_baba/features/inventory/utils/rack_location_capacity.dart';
import 'package:billing_baba/features/inventory/models/mappers/item_mapper.dart';
import 'package:billing_baba/features/inventory/models/mappers/item_supplier_mapper.dart';
import 'package:billing_baba/features/inventory/models/mappers/movement_mapper.dart';
import 'package:billing_baba/features/inventory/models/mappers/price_history_mapper.dart';
import 'package:billing_baba/features/inventory/models/mappers/unit_mapper.dart';
import 'package:billing_baba/features/inventory/models/paginated_inventory_items.dart';
import 'package:billing_baba/features/inventory/models/price_history_model.dart';
import 'package:billing_baba/features/inventory/models/product_transaction_model.dart';
import 'package:billing_baba/features/inventory/models/requests/brand_requests.dart';
import 'package:billing_baba/features/inventory/models/requests/category_requests.dart';
import 'package:billing_baba/features/inventory/models/requests/godown_requests.dart';
import 'package:billing_baba/features/inventory/models/requests/item_bom_requests.dart';
import 'package:billing_baba/features/inventory/models/requests/item_requests.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_tax_codec.dart';
import 'package:billing_baba/features/inventory/models/requests/movement_requests.dart';
import 'package:billing_baba/features/inventory/models/requests/unit_requests.dart';
import 'package:billing_baba/features/inventory/models/tier_price_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/utils/inventory_item_catalog_status.dart';
import 'package:billing_baba/features/purchases/data/purchase_local_data_source.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

export 'inventory_error_mapper.dart'
    show InventoryException, InventoryOfflineException;

part 'inventory_service.g.dart';

@Riverpod(keepAlive: true)
Future<InventoryService> inventoryService(Ref ref) async {
  final api = await ref.watch(apiClientProvider.future);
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

  // Rebuild when the active business changes so item ops get a fresh business id.
  final currentBusiness = ref.watch(currentBusinessProvider);

  final remote = InventoryRemoteDataSource(api.dio);
  String businessIdReader() {
    final fromProfile =
        currentBusiness?.id.trim() ??
        ref.read(currentBusinessProvider)?.id.trim() ??
        '';
    if (fromProfile.isNotEmpty) return fromProfile;
    return storage.read(StorageKeys.lastOpenedBusinessId)?.trim() ?? '';
  }

  String? deviceIdReader() => deviceId;

  final repository = InventoryRepository(
    remote: remote,
    local: DriftInventoryLocalDataSource(CategoryLocalSource(db)),
    syncQueue: queue,
    businessIdReader: businessIdReader,
    deviceIdReader: deviceIdReader,
    metadata: SyncMetadataStore(storage),
    stockLocal: InventoryStockLocalDataSource(db),
    movementProjector: InventoryMovementProjector(db),
    stockApplier: InventoryDocumentStockApplier(
      stockLocal: InventoryStockLocalDataSource(db),
      salesLocal: SalesLocalDataSource(db),
      purchaseLocal: PurchaseLocalDataSource(db),
      godowns: GodownLocalSource(db),
    ),
    items: ItemMasterRepository(
      local: ItemLocalSource(db),
      syncQueue: queue,
      remote: remote,
      businessIdReader: businessIdReader,
      deviceIdReader: deviceIdReader,
      stockLocal: InventoryStockLocalDataSource(db),
      godowns: GodownLocalSource(db),
      itemLocations: ItemLocationLocalSource(db),
    ),
    units: UnitMasterRepository(
      local: UnitLocalSource(db),
      syncQueue: queue,
      remote: remote,
      businessIdReader: businessIdReader,
      deviceIdReader: deviceIdReader,
    ),
    godowns: GodownMasterRepository(
      local: GodownLocalSource(db),
      syncQueue: queue,
      remote: remote,
      businessIdReader: businessIdReader,
      deviceIdReader: deviceIdReader,
    ),
    brands: BrandMasterRepository(
      local: BrandLocalSource(db),
      syncQueue: queue,
      remote: remote,
      businessIdReader: businessIdReader,
      deviceIdReader: deviceIdReader,
    ),
    itemSuppliers: ItemSupplierMasterRepository(
      local: ItemSupplierLocalSource(db),
      syncQueue: queue,
      remote: remote,
      storage: storage,
      businessIdReader: businessIdReader,
      deviceIdReader: deviceIdReader,
    ),
    itemBom: ItemBomMasterRepository(
      materialsLocal: ItemBomMaterialLocalSource(db),
      costsLocal: ItemBomCostLocalSource(db),
      syncQueue: queue,
      remote: remote,
      businessIdReader: businessIdReader,
      deviceIdReader: deviceIdReader,
    ),
    itemAlternatives: ItemAlternativeMasterRepository(
      local: ItemAlternativeLocalSource(db),
      syncQueue: queue,
      remote: ItemAlternativesRemoteDataSource(api.dio),
      items: ItemLocalSource(db),
      brands: BrandLocalSource(db),
      categories: CategoryLocalSource(db),
      stockLocal: InventoryStockLocalDataSource(db),
      businessIdReader: businessIdReader,
      deviceIdReader: deviceIdReader,
    ),
    itemTierPrices: ItemTierPriceMasterRepository(
      local: ItemTierPriceLocalSource(db),
      syncQueue: queue,
      remote: remote,
      storage: storage,
      businessIdReader: businessIdReader,
      deviceIdReader: deviceIdReader,
    ),
    unitConversions: UnitConversionMasterRepository(
      local: UnitConversionLocalSource(db),
      unitsLocal: UnitLocalSource(db),
      syncQueue: queue,
      remote: remote,
      businessIdReader: businessIdReader,
      deviceIdReader: deviceIdReader,
    ),
  );
  return InventoryService(
    repository: repository,
    mediaRepository: ItemMediaRepository(api.dio),
  );
}

class InventoryService {
  InventoryService({
    required this._repository,
    ItemMediaRepository? mediaRepository,
  }) : _media = mediaRepository;

  static const inventoryPageSize = 80;

  final InventoryRepository _repository;
  final ItemMediaRepository? _media;

  bool _isRefreshing = false;
  bool get isRefreshing => _isRefreshing;

  Future<void> refreshInBackground(Future<void> Function() refresh) async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    try {
      await refresh();
    } finally {
      _isRefreshing = false;
    }
  }

  Future<List<InventoryCategory>> fetchCategories({String? searchQuery}) async {
    try {
      final dtos = await _fetchAllPages<CategoryDto>(
        fetchPage: (page) async {
          final response = await _repository.getCategories(
            CategoryListQuery(page: page, limit: 100, q: searchQuery),
          );
          return (response.categories, response.meta.total);
        },
      );
      return dtos.map(CategoryMapper.fromDto).toList();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<InventoryCategory> createCategory(
    String name, {
    String? parentCategoryId,
  }) async {
    try {
      final dto = await _repository.createCategory(
        CreateCategoryRequest(
          name: name.trim(),
          parentCategoryId: parentCategoryId,
        ),
      );
      return CategoryMapper.fromDto(dto);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<InventoryCategory> updateCategory(String id, String name) async {
    try {
      final dto = await _repository.updateCategory(
        id,
        UpdateCategoryRequest(name: name.trim()),
      );
      return CategoryMapper.fromDto(dto);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> deleteCategory(String id) async {
    try {
      await _repository.deleteCategory(id);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<List<BrandModel>> fetchBrands({String? searchQuery}) async {
    try {
      final dtos = await _fetchAllPages(
        fetchPage: (page) async {
          final response = await _repository.getBrands(
            BrandListQuery(page: page, limit: 100, q: searchQuery),
          );
          return (response.brands, response.meta.total);
        },
      );
      return dtos.map(BrandMapper.fromDto).toList();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<BrandModel> createBrand(String name) async {
    try {
      final dto = await _repository.createBrand(
        CreateBrandRequest(name: name.trim()),
      );
      return BrandMapper.fromDto(dto);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<BrandModel> updateBrand(String id, String name) async {
    try {
      final dto = await _repository.updateBrand(
        id,
        UpdateBrandRequest(name: name.trim()),
      );
      return BrandMapper.fromDto(dto);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> deleteBrand(String id) async {
    try {
      await _repository.deleteBrand(id);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<Map<String, List<String>>> fetchItemSuppliersMap() async {
    try {
      await _repository.ensureItemSuppliersMigrated();
      return await _repository.getItemSuppliersMap();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<List<ItemSupplierModel>> fetchItemSuppliers(String itemId) async {
    try {
      final dtos = await _repository.getItemSuppliers(itemId);
      return dtos.map(ItemSupplierMapper.fromDto).toList();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> replaceItemSuppliers(
    String itemId,
    List<String> partyIds, {
    String? defaultPartyId,
  }) async {
    try {
      await _repository.replaceItemSuppliers(
        itemId,
        partyIds,
        defaultPartyId: defaultPartyId,
      );
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> removeItemSuppliers(String itemId) async {
    try {
      await _repository.removeItemSuppliers(itemId);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<ItemBomModel> fetchItemBom(String itemId) async {
    try {
      final dto = await _repository.getItemBom(itemId);
      return ItemBomMapper.fromDto(dto);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> replaceItemBom(
    String itemId,
    ReplaceItemBomRequest request,
  ) async {
    try {
      await _repository.replaceItemBom(itemId, request);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> removeItemBom(String itemId) async {
    try {
      await _repository.removeItemBom(itemId);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  /// Whether another active item already has this name (duplicates allowed).
  Future<bool> hasActiveItemNameConflict(
    String name, {
    String? excludeItemId,
  }) => _repository.hasActiveItemNameConflict(
    name,
    excludeItemId: excludeItemId,
  );

  Future<void> replaceItemAlternatives(
    String itemId,
    List<String> alternativeItemIds,
  ) async {
    try {
      await _repository.replaceItemAlternatives(itemId, alternativeItemIds);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<Map<String, Map<String, double>>> fetchItemTierPricesMap() async {
    try {
      await _repository.ensureItemTierPricesMigrated();
      return await _repository.getItemTierPricesMap();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> replaceItemTierPrices(
    String itemId,
    Map<String, double> tierPrices,
  ) async {
    try {
      await _repository.replaceItemTierPrices(itemId, tierPrices);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> removeItemTierPrices(String itemId) async {
    try {
      await _repository.removeItemTierPrices(itemId);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<List<InventoryUnit>> fetchUnits({String? searchQuery}) async {
    try {
      final dtos = await _fetchAllPages<UnitListDto>(
        fetchPage: (page) async {
          final response = await _repository.getUnits(
            UnitListQuery(page: page, limit: 100, q: searchQuery),
          );
          return (response.units, response.meta.total);
        },
      );
      return dtos.map(UnitMapper.fromListDto).toList();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<InventoryUnit> getUnit(String id) async {
    try {
      final dto = await _repository.getUnit(id);
      return UnitMapper.fromDetailDto(dto);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<List<UnitConversion>> fetchUnitConversions({
    String? fromUnitId,
    String? toUnitId,
    int limit = 20,
  }) async {
    try {
      final response = await _repository.getUnitConversions(
        UnitConversionListQuery(
          fromUnitId: fromUnitId,
          toUnitId: toUnitId,
          limit: limit,
        ),
      );
      return response.conversions.map(UnitConversionMapper.fromDto).toList();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<InventoryUnit> createUnit({
    required String fullName,
    required String shortName,
  }) async {
    try {
      final dto = await _repository.createUnit(
        CreateUnitRequest(
          name: fullName.trim(),
          shortName: shortName.trim().toUpperCase(),
        ),
      );
      return UnitMapper.fromDetailDto(dto);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<InventoryUnit> updateUnit({
    required String id,
    String? fullName,
    String? shortName,
  }) async {
    try {
      final dto = await _repository.updateUnit(
        id,
        UpdateUnitRequest(
          name: fullName?.trim(),
          shortName: shortName?.trim().toUpperCase(),
        ),
      );
      return UnitMapper.fromDetailDto(dto);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> deleteUnit(String id) async {
    try {
      await _repository.deleteUnit(id);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<UnitConversion> createUnitConversion({
    required String fromUnitId,
    required String toUnitId,
    required double factor,
  }) async {
    try {
      final dto = await _repository.createUnitConversion(
        CreateUnitConversionRequest(
          fromUnitId: fromUnitId,
          toUnitId: toUnitId,
          conversionFactor: _formatDecimal(factor),
        ),
      );
      return UnitConversionMapper.fromDto(dto);
    } on UnitConversionConflictException catch (error) {
      throw InventoryException(error.message);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> deleteUnitConversion(String id) async {
    try {
      await _repository.deleteUnitConversion(id);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<List<GodownModel>> fetchGodowns({String? searchQuery}) async {
    try {
      final dtos = await _fetchAllPages(
        fetchPage: (page) async {
          final response = await _repository.getGodowns(
            GodownListQuery(page: page, limit: 100, q: searchQuery),
          );
          return (response.godowns, response.meta.total);
        },
      );
      return dtos.map(GodownMapper.fromDto).toList();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<GodownModel?> getDefaultGodown() async {
    final godowns = await fetchGodowns();
    if (godowns.isEmpty) return null;
    return godowns.firstWhere(
      (godown) => godown.isDefault,
      orElse: () => godowns.first,
    );
  }

  Future<GodownModel> createGodown(String name, {String? address}) async {
    try {
      final dto = await _repository.createGodown(
        CreateGodownRequest(name: name.trim(), address: address?.trim()),
      );
      return GodownMapper.fromDto(dto);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<GodownModel> updateGodown(
    String id, {
    String? name,
    String? address,
  }) async {
    try {
      final dto = await _repository.updateGodown(
        id,
        UpdateGodownRequest(name: name?.trim(), address: address?.trim()),
      );
      return GodownMapper.fromDto(dto);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> deleteGodown(String id) async {
    try {
      await _repository.deleteGodown(id);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<UnitConversion> updateUnitConversion({
    required String id,
    required double factor,
  }) async {
    try {
      final dto = await _repository.updateUnitConversion(
        id,
        UpdateUnitConversionRequest(conversionFactor: _formatDecimal(factor)),
      );
      return UnitConversionMapper.fromDto(dto);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<List<ItemImageModel>> fetchItemImages(String itemId) async {
    try {
      final dtos = await _repository.getItemImages(itemId);
      return dtos.map(ItemImageMapper.fromDto).toList();
    } on DioException catch (error) {
      // Soft-fail gallery loads: auth refresh is handled by the interceptor,
      // and offline / post-refresh gaps should not blank the item form.
      if (error.response?.statusCode == 401 ||
          error.response?.statusCode == 403 ||
          NetworkExceptionClassifier.isConnectivityError(error)) {
        return const [];
      }
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<ItemImageModel> addItemImage(
    String itemId, {
    required String imageUrl,
    bool isPrimary = false,
  }) async {
    try {
      final dto = await _repository.createItemImage(
        itemId,
        CreateItemImageRequest(imageUrl: imageUrl.trim(), isPrimary: isPrimary),
      );
      return ItemImageMapper.fromDto(dto);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<ItemImageModel> updateItemImage(
    String itemId,
    String imageId, {
    String? imageUrl,
    bool? isPrimary,
  }) async {
    try {
      final dto = await _repository.updateItemImage(
        itemId,
        imageId,
        UpdateItemImageRequest(
          imageUrl: imageUrl?.trim(),
          isPrimary: isPrimary,
        ),
      );
      return ItemImageMapper.fromDto(dto);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> deleteItemImage(String itemId, String imageId) async {
    try {
      if (_media != null) {
        await _media.deleteItemImage(itemId, imageId);
        return;
      }
      await _repository.deleteItemImage(itemId, imageId);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<ItemImageModel> uploadItemImage(
    String itemId, {
    required Uint8List bytes,
    required String mimeType,
    bool isPrimary = false,
    String? replacesImageId,
    void Function(double progress)? onProgress,
  }) async {
    final media = _media;
    if (media == null) {
      throw const InventoryException('Media upload is not configured.');
    }

    try {
      final result = await media.uploadItemImage(
        itemId: itemId,
        bytes: bytes,
        mimeType: mimeType,
        isPrimary: isPrimary,
        replacesImageId: replacesImageId,
        onProgress: onProgress,
      );
      return ItemImageMapper.fromUploadResult(result);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> setPrimaryItemImage(String itemId, String imageId) async {
    final media = _media;
    if (media == null) {
      throw const InventoryException('Media upload is not configured.');
    }

    try {
      await media.setPrimaryItemImage(itemId, imageId);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> reorderItemImages(
    String itemId,
    List<String> imageIds,
  ) async {
    final media = _media;
    if (media == null) {
      throw const InventoryException('Media upload is not configured.');
    }

    try {
      await media.reorderItemImages(itemId, imageIds);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<({String url, DateTime? takenAt})> uploadRackPhoto({
    required String locationId,
    required Uint8List bytes,
    required String mimeType,
    String? employeeLabel,
  }) async {
    final media = _media;
    if (media == null) {
      throw const InventoryException('Media upload is not configured.');
    }

    try {
      final result = await media.uploadRackPhoto(
        locationId: locationId,
        bytes: bytes,
        mimeType: mimeType,
        employeeLabel: employeeLabel,
      );
      final url = result['photo_url'] as String?;
      if (url == null || url.isEmpty) {
        throw const InventoryException('Rack photo upload returned no URL.');
      }
      final takenRaw = result['photo_taken_at'] as String?;
      final takenAt = takenRaw == null
          ? null
          : DateTime.tryParse(takenRaw)?.toLocal();
      await _repository.itemLocations.patchPhoto(
        locationId: locationId,
        photoUrl: url,
        photoTakenAt: takenAt,
      );
      return (url: url, takenAt: takenAt);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> deleteRackPhoto(String locationId) async {
    final media = _media;
    if (media == null) {
      throw const InventoryException('Media upload is not configured.');
    }

    try {
      await media.deleteRackPhoto(locationId);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<List<TierPriceModel>> upsertTierPrices(
    String itemId,
    List<CreateItemTierPriceRequest> tierPrices,
  ) async {
    try {
      final dtos = await _repository.upsertItemTierPrices(
        itemId,
        UpsertTierPricesRequest(tierPrices: tierPrices),
      );
      return dtos
          .map(
            (tier) => TierPriceModel(
              pricingTier: tier.pricingTier,
              price: double.tryParse(tier.price) ?? 0,
            ),
          )
          .toList();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> deleteTierPrice(String itemId, String tier) async {
    try {
      await _repository.deleteItemTierPrice(itemId, tier);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<List<TierPriceModel>> fetchItemTierPrices(String itemId) async {
    try {
      final local = await _repository.getItemTierPricesForItem(itemId);
      if (local.isNotEmpty) {
        return local
            .map(
              (tier) => TierPriceModel(
                pricingTier: tier.pricingTier,
                price: tier.price,
              ),
            )
            .toList();
      }
      final dtos = await _repository.getItemTierPrices(itemId);
      return dtos
          .map(
            (tier) => TierPriceModel(
              pricingTier: tier.pricingTier,
              price: double.tryParse(tier.price) ?? 0,
            ),
          )
          .toList();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<List<ItemLocationModel>> fetchItemLocations(String itemId) async {
    try {
      final locations = await _fetchAllPages(
        fetchPage: (page) async {
          final response = await _repository.getItemLocations(
            page: page,
            itemId: itemId,
          );
          return (response.locations, response.meta.total);
        },
      );
      return locations.map(ItemLocationMapper.fromDto).toList();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<ItemLocationModel?> findItemLocationForGodown({
    required String itemId,
    required String godownId,
  }) async {
    final local = await _repository.getLocalItemLocationForGodown(
      itemId: itemId,
      godownId: godownId,
    );
    if (local != null) return local;
    try {
      final locations = await fetchItemLocations(itemId);
      return locations
          .where((location) => location.godownId == godownId)
          .firstOrNull;
    } on Object {
      return null;
    }
  }

  /// Ensures a server-side `item_locations` row exists and returns it.
  /// Local-only ids must not be used for rack photo/history REST calls.
  Future<ItemLocationModel?> ensureServerItemLocationForGodown({
    required String itemId,
    String? godownId,
    String? rack,
    int? rackCapacity,
  }) async {
    final resolvedGodown = godownId ?? (await getDefaultGodown())?.id;
    if (resolvedGodown == null || resolvedGodown.isEmpty) return null;

    final shelf = RackLocationCapacity.toShelf(rackCapacity ?? 0);
    final rackValue = rack?.trim();
    final rackPayload = rackValue == null || rackValue.isEmpty
        ? null
        : rackValue;

    try {
      final remote = await _repository.refreshItemLocationsFromRemote(itemId);
      var existing = remote
          .where((dto) => dto.godownId == resolvedGodown)
          .map(ItemLocationMapper.fromDto)
          .firstOrNull;
      if (existing == null && remote.isNotEmpty) {
        // Godown id may differ locally until godown sync remaps; use the
        // sole location row when unambiguous.
        if (remote.length == 1) {
          existing = ItemLocationMapper.fromDto(remote.first);
        }
      }
      if (existing != null) {
        final rackChanged =
            rackPayload != null && (existing.rack?.trim() ?? '') != rackPayload;
        final shelfChanged =
            shelf != null && (existing.shelf?.trim() ?? '') != shelf;
        if (rackChanged || shelfChanged) {
          try {
            return await updateItemLocation(
              existing.id,
              rack: rackPayload,
              shelf: shelf,
            );
          } on Object {
            return existing;
          }
        }
        return existing;
      }
    } on InventoryOfflineException {
      return null;
    } on DioException {
      // Location list may fail transiently; still attempt create below.
    }

    try {
      return await createItemLocation(
        itemId: itemId,
        godownId: resolvedGodown,
        rack: rackPayload,
        shelf: shelf,
      );
    } on InventoryException {
      try {
        final remote = await _repository.refreshItemLocationsFromRemote(itemId);
        return remote
            .where((dto) => dto.godownId == resolvedGodown)
            .map(ItemLocationMapper.fromDto)
            .firstOrNull;
      } on Object {
        return null;
      }
    }
  }

  static const rackLocationHistoryLimit = 5;

  Future<List<ItemLocationHistoryModel>> fetchItemLocationHistory(
    String locationId, {
    int limit = rackLocationHistoryLimit,
  }) async {
    try {
      final response = await _repository.getItemLocationHistory(
        locationId,
        limit: limit,
      );
      return response.records.map(ItemLocationHistoryMapper.fromDto).toList();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<ItemLocationModel> createItemLocation({
    required String itemId,
    required String godownId,
    String? rack,
    String? shelf,
    String? employeeLabel,
  }) async {
    try {
      final dto = await _repository.createItemLocation(
        CreateItemLocationRecordRequest(
          itemId: itemId,
          godownId: godownId,
          rack: rack,
          shelf: shelf,
          employeeLabel: employeeLabel,
        ),
      );
      return ItemLocationMapper.fromDto(dto);
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) rethrow;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<ItemLocationModel> updateItemLocation(
    String id, {
    String? rack,
    String? shelf,
    String? employeeLabel,
  }) async {
    try {
      final dto = await _repository.updateItemLocation(
        id,
        UpdateItemLocationRecordRequest(
          rack: rack,
          shelf: shelf,
          employeeLabel: employeeLabel,
        ),
      );
      await _repository.itemLocations.patchRackShelf(
        locationId: id,
        rack: rack,
        shelf: shelf,
      );
      return ItemLocationMapper.fromDto(dto);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> deleteItemLocation(String id) async {
    try {
      await _repository.deleteItemLocation(id);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<List<PriceHistoryModel>> fetchItemPriceHistory(String itemId) async {
    try {
      final records = await _fetchAllPages(
        fetchPage: (page) async {
          final response = await _repository.getItemPriceHistory(
            itemId,
            page: page,
          );
          return (response.records, response.meta.total);
        },
      );
      return records.map(PriceHistoryMapper.fromDto).toList();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<List<StockLevelDto>> fetchItemStockLevels(String itemId) async {
    final local = await _repository.listLocalStockLevelsForItem(itemId);
    if (local.isNotEmpty) return local;

    try {
      return _fetchAllPages<StockLevelDto>(
        fetchPage: (page) async {
          final response = await _repository.getStockLevels(
            StockLevelListQuery(page: page, itemId: itemId),
          );
          return (response.stockLevels, response.meta.total);
        },
      );
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> createMovement(CreateMovementRequest request) async {
    await _repository.createMovement(request);
  }

  Future<void> deleteStockAdjustment(String movementId) async {
    final deleted = await _repository.deleteStockAdjustment(movementId);
    if (!deleted) {
      throw const InventoryException('Stock adjustment could not be deleted');
    }
  }

  Future<List<InventoryItem>> fetchItems({
    String? searchQuery,
    ItemType? type,
    String? categoryId,
  }) async {
    try {
      final page = await fetchItemsPage(
        searchQuery: searchQuery,
        type: type,
        categoryId: categoryId,
      );
      if (!page.hasMore) {
        return page.items;
      }

      final all = List<InventoryItem>.from(page.items);
      var offset = all.length;
      while (offset < page.totalCount) {
        final next = await fetchItemsPage(
          offset: offset,
          searchQuery: searchQuery,
          type: type,
          categoryId: categoryId,
        );
        all.addAll(next.items);
        offset = all.length;
        if (!next.hasMore) break;
      }
      return all;
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<PaginatedInventoryItems> fetchItemsPage({
    int limit = inventoryPageSize,
    int offset = 0,
    String? searchQuery,
    ItemType? type,
    String? categoryId,
  }) async {
    try {
      final total = await _repository.countItemsPage(
        searchQuery: searchQuery,
        type: type,
        categoryId: CategoryMapper.toApiCategoryId(categoryId),
      );
      final itemDtos = await _repository.listItemsPage(
        limit: limit,
        offset: offset,
        searchQuery: searchQuery,
        type: type,
        categoryId: CategoryMapper.toApiCategoryId(categoryId),
      );
      final items = await _mapItemDtosToInventoryItems(itemDtos);
      return PaginatedInventoryItems(
        items: items,
        totalCount: total,
        hasMore: offset + items.length < total,
      );
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Stream<PaginatedInventoryItems> watchItemsPage({
    int limit = inventoryPageSize,
    int offset = 0,
    String? searchQuery,
    ItemType? type,
    String? categoryId,
  }) async* {
    final apiCategoryId = CategoryMapper.toApiCategoryId(categoryId);
    await for (final itemDtos in _repository.watchItemsPage(
      limit: limit,
      offset: offset,
      searchQuery: searchQuery,
      type: type,
      categoryId: apiCategoryId,
    )) {
      try {
        final total = await _repository.countItemsPage(
          searchQuery: searchQuery,
          type: type,
          categoryId: apiCategoryId,
        );
        final items = await _mapItemDtosToInventoryItems(itemDtos);
        yield PaginatedInventoryItems(
          items: items,
          totalCount: total,
          hasMore: offset + items.length < total,
        );
      } on DioException catch (error) {
        InventoryErrorMapper.mapAndThrow(error);
      }
    }
  }

  /// Active items of [businessId] read from local storage only. Works for any
  /// business on this device, not just the open one (no session switch).
  Future<List<InventoryItem>> loadCachedItemsOfBusiness(
    String businessId,
  ) async {
    final id = businessId.trim();
    if (id.isEmpty) return const [];
    final dtos = await _repository.listLocalItemsOfBusiness(id);
    if (dtos.isEmpty) return const [];
    final stock = await _repository.localStockQuantitiesOfBusiness(id);
    return [
      for (final dto in dtos)
        ItemMapper.fromListDto(dto, quantity: stock[dto.id]),
    ];
  }

  Future<List<InventoryItem>> _mapItemDtosToInventoryItems(
    List<ItemListDto> itemDtos,
  ) async {
    if (itemDtos.isEmpty) return const [];

    final stockByItem = await _repository.localStockQuantitiesForItems(
      itemDtos.map((dto) => dto.id),
    );

    return itemDtos.map((dto) {
      final stockQty = stockByItem[dto.id];
      final quantity = stockQty ?? _parseDecimal(dto.quantity);
      final stockValue = quantity == null
          ? null
          : InventoryStockCalculator.resolveStockValue(
              quantity: quantity,
              purchasePrice: _parseDecimal(dto.purchasePrice),
            );
      return ItemMapper.fromListDto(
        dto,
        quantity: quantity,
        stockValue: stockValue,
        reservedQuantity: _parseDecimal(dto.reservedQuantity),
        availableForSale: _parseDecimal(dto.availableForSale),
      );
    }).toList();
  }

  Future<InventoryItem> getItem(String id) async {
    try {
      final dto = await fetchItemDetailDto(id);
      final localQty = await _repository.localStockQuantityForItem(id);

      try {
        final stockLevels = await _fetchAllPages<StockLevelDto>(
          fetchPage: (page) async {
            final response = await _repository.getStockLevels(
              StockLevelListQuery(page: page, itemId: id),
            );
            return (response.stockLevels, response.meta.total);
          },
        );
        final stock = StockLevelMapper.aggregateByItem(stockLevels)[id];
        final quantity = localQty != 0
            ? localQty
            : (stock?.quantity ?? localQty);
        return ItemMapper.fromDetailDto(
          dto,
          quantity: quantity,
          stockValue: stock?.stockValue,
          reservedQuantity: _parseDecimal(dto.reservedQuantity),
          availableForSale: _parseDecimal(dto.availableForSale),
        );
      } on DioException {
        return ItemMapper.fromDetailDto(
          dto,
          quantity: localQty,
          reservedQuantity: _parseDecimal(dto.reservedQuantity),
          availableForSale: _parseDecimal(dto.availableForSale),
        );
      }
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<ItemDetailDto> fetchItemDetailDto(String id) async {
    try {
      return await _repository.getItem(id);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<Map<String, List<String>>> fetchAlternativesIndex() async {
    try {
      return await _repository.getAlternativesIndex();
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<InventoryItem> createItemFromForm(
    AddItemFormState form,
    List<InventoryUnit> units, {
    int? quantityDecimalPlaces,
  }) async {
    final baseUnit =
        _resolveUnit(form.baseUnitId, units) ??
        (form.itemType == ItemType.service
            ? resolveDefaultServiceUnit(units)
            : null);
    if (baseUnit == null) {
      throw const InventoryException('Please select a base unit.');
    }

    final defaultGodown = form.godownId == null
        ? await getDefaultGodown()
        : null;
    final request = AddItemFormMapper.toCreateRequest(
      form,
      baseUnitShortName: baseUnit.shortName,
      openingGodownId: form.godownId ?? defaultGodown?.id,
      godownIdForLocation: form.godownId ?? defaultGodown?.id,
      quantityDecimalPlaces:
          quantityDecimalPlaces ??
          ItemSettings.defaults().quantityDecimalPlaces,
    );

    try {
      final dto = await _repository.createItem(request);
      final qty = await _repository.localStockQuantityForItem(dto.id);
      return ItemMapper.fromDetailDto(
        dto,
        quantity: qty > 0 ? qty : _parseDecimal(dto.quantity),
      );
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) throw validation;
      InventoryErrorMapper.mapAndThrow(error);
    } on Object {
      rethrow;
    }
  }

  /// Merges imported values into an existing item: fills sale price, purchase
  /// price and HSN where given, and adds [addQuantity] to stock as an
  /// adjustment. Other fields on the item are left as they are.
  Future<void> mergeImportedItem({
    required InventoryItem item,
    double salePrice = 0,
    double purchasePrice = 0,
    String hsnCode = '',
    double addQuantity = 0,
  }) async {
    final hsn = hsnCode.trim();
    final hasDetails = salePrice > 0 || purchasePrice > 0 || hsn.isNotEmpty;
    try {
      if (hasDetails) {
        await _repository.updateItem(
          item.id,
          UpdateItemRequest(
            salePrice: salePrice > 0 ? salePrice.toStringAsFixed(2) : null,
            purchasePrice: purchasePrice > 0
                ? purchasePrice.toStringAsFixed(2)
                : null,
            hsnCode: hsn.isNotEmpty ? hsn : null,
          ),
        );
      }
      if (addQuantity > 0 && item.type == ItemType.product) {
        final godown = await getDefaultGodown();
        if (godown == null) {
          throw const InventoryException(
            'No godown found to add the imported stock to.',
          );
        }
        await createMovement(
          CreateMovementRequest(
            itemId: item.id,
            godownId: godown.id,
            movementType: 'adjustment',
            quantityDelta: addQuantity.toString(),
            costPerUnit: purchasePrice > 0
                ? purchasePrice.toStringAsFixed(2)
                : null,
            notes: 'Merged from Excel import',
            unit: item.baseUnitShortName,
          ),
        );
      }
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  /// Saves GST-inclusive selling rate for items whose purchase price is ex-tax.
  Future<InventoryItem> saveGstInclusiveSalePrice({
    required String itemId,
    required double gstInclusivePrice,
  }) async {
    if (gstInclusivePrice <= 0) {
      throw const InventoryException('Enter a valid GST selling rate.');
    }

    final detail = await fetchItemDetailDto(itemId);
    final merged = Map<String, String>.from(
      ItemPricingTaxCodec.decodeAllStringFields(detail.customFields),
    );
    ItemPricingTaxCodec.setGstInclusiveSalePrice(merged, gstInclusivePrice);

    final price = gstInclusivePrice == gstInclusivePrice.roundToDouble()
        ? gstInclusivePrice.toStringAsFixed(0)
        : gstInclusivePrice.toStringAsFixed(2);

    try {
      final dto = await _repository.updateItem(
        itemId,
        UpdateItemRequest(
          salePrice: price,
          customFields: merged,
        ),
      );
      return ItemMapper.fromDetailDto(
        dto,
        quantity: _parseDecimal(dto.quantity),
        reservedQuantity: _parseDecimal(dto.reservedQuantity),
        availableForSale: _parseDecimal(dto.availableForSale),
      );
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) throw validation;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<InventoryItem> updateItemFromForm(
    String itemId,
    AddItemFormState form,
    List<InventoryUnit> units, {
    double? initialOpeningQty,
    int? quantityDecimalPlaces,
  }) async {
    final baseUnit =
        _resolveUnit(form.baseUnitId, units) ??
        (form.itemType == ItemType.service
            ? resolveDefaultServiceUnit(units)
            : null);
    if (baseUnit == null) {
      throw const InventoryException('Please select a base unit.');
    }

    final defaultGodown = form.godownId == null
        ? await getDefaultGodown()
        : null;
    final request = AddItemFormMapper.toUpdateRequest(
      form,
      baseUnitShortName: baseUnit.shortName,
      openingGodownId: form.godownId ?? defaultGodown?.id,
      godownIdForLocation: form.godownId ?? defaultGodown?.id,
      initialOpeningQty: initialOpeningQty,
      quantityDecimalPlaces:
          quantityDecimalPlaces ??
          ItemSettings.defaults().quantityDecimalPlaces,
    );

    try {
      final dto = await _repository.updateItem(itemId, request);
      final qty = await _repository.localStockQuantityForItem(itemId);
      return ItemMapper.fromDetailDto(
        dto,
        quantity: qty > 0 ? qty : _parseDecimal(dto.quantity),
        reservedQuantity: _parseDecimal(dto.reservedQuantity),
        availableForSale: _parseDecimal(dto.availableForSale),
      );
    } on DioException catch (error) {
      final validation = ApiErrorParser.parseValidation(error);
      if (validation != null) throw validation;
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> deleteItem(String id) async {
    try {
      await _repository.deleteItem(id);
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> bulkSetCatalogActive({
    required List<InventoryItem> items,
    required bool active,
  }) async {
    try {
      for (final item in items) {
        final keywords = applyCatalogInactiveFlag(
          item.searchKeywords,
          inactive: !active,
        );
        await _repository.updateItem(
          item.id,
          UpdateItemRequest(searchKeywords: keywords),
        );
      }
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> bulkAssignBarcodes({
    required List<InventoryItem> items,
    bool onlyWithoutBarcode = true,
  }) async {
    try {
      final used = <String>{
        for (final item in items)
          if ((item.barcode?.trim() ?? '').isNotEmpty) item.barcode!.trim(),
      };
      for (final item in items) {
        final existing = item.barcode?.trim();
        if (onlyWithoutBarcode && existing != null && existing.isNotEmpty) {
          continue;
        }
        final code = generateItemCode(exclude: used);
        used.add(code);
        await _repository.updateItem(
          item.id,
          UpdateItemRequest(barcode: code),
        );
      }
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> bulkAssignBaseUnit({
    required List<InventoryItem> items,
    required String baseUnitShortName,
  }) async {
    try {
      for (final item in items) {
        await _repository.updateItem(
          item.id,
          UpdateItemRequest(baseUnit: baseUnitShortName),
        );
      }
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  /// Number of active items of [type] (used to decide whether a type-scope
  /// change needs a "convert existing items" confirmation).
  Future<int> countItemsOfType(ItemType type) async {
    final items = await fetchItems(type: type);
    return items.length;
  }

  /// Converts every active item of type [from] into type [to]. Services never
  /// track stock; products converted from services start with tracking on.
  Future<int> convertAllItemsType({
    required ItemType from,
    required ItemType to,
  }) async {
    try {
      final items = await fetchItems(type: from);
      for (final item in items) {
        await _repository.updateItem(
          item.id,
          UpdateItemRequest(
            itemType: to == ItemType.service ? 'service' : 'product',
            hasStockTracking: to == ItemType.product,
          ),
        );
      }
      return items.length;
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  /// Saves each draft on its own so one bad row does not block the rest.
  Future<BulkRowUpdateOutcome> bulkUpdateItemRows({
    required List<BulkItemRowDraft> drafts,
  }) async {
    final updatedIds = <String>[];
    final failures = <String>[];
    if (drafts.isEmpty) return BulkRowUpdateOutcome(updatedIds, failures);

    final defaultGodownId = (await getDefaultGodown())?.id;

    for (final draft in drafts) {
      if (!draft.hasAnyChanges) continue;
      final label = draft.name.trim().isEmpty ? 'Item' : draft.name.trim();

      if (draft.needsGodown && defaultGodownId == null) {
        failures.add(
          '$label: no default godown, so opening stock / location cannot be saved.',
        );
        continue;
      }

      try {
        Map<String, String>? existingCustomFields;
        if (draft.needsItemDetail) {
          final detail = await fetchItemDetailDto(draft.itemId);
          existingCustomFields = ItemPricingTaxCodec.decodeAllStringFields(
            detail.customFields,
          );
        }

        final rackLocation =
            draft.needsExistingLocation && defaultGodownId != null
            ? await findItemLocationForGodown(
                itemId: draft.itemId,
                godownId: defaultGodownId,
              )
            : null;

        final request = draft.buildUpdateRequest(
          defaultGodownId: defaultGodownId,
          existingCustomFields: existingCustomFields,
          existingRack: rackLocation?.rack,
          existingShelf: rackLocation?.shelf,
        );
        if (request == null) continue;
        // A wholesale-only edit has nothing to send to the item itself.
        if (request.toJson().isNotEmpty) {
          await _repository.updateItem(draft.itemId, request);
        }
        if (draft.wholesalePriceChanged) {
          final tiers = await _repository.getItemTierPricesMap();
          await _repository.replaceItemTierPrices(
            draft.itemId,
            draft.tierPricesAfter(tiers[draft.itemId] ?? const {}),
          );
        }
        updatedIds.add(draft.itemId);
      } on DioException catch (error) {
        failures.add('$label: ${InventoryErrorMapper.messageFor(error)}');
      } catch (error) {
        failures.add('$label: ${InventoryErrorMapper.messageFor(error)}');
      }
    }
    return BulkRowUpdateOutcome(updatedIds, failures);
  }

  Future<void> moveItemsToBrand({
    required List<String> itemIds,
    required String brandId,
    required bool removeFromExistingBrand,
  }) async {
    final apiBrandId = BrandMapper.toApiBrandId(brandId);
    try {
      for (final itemId in itemIds) {
        final item = await getItem(itemId);
        final hasExistingBrand =
            item.brandId != null && item.brandId != unbrandedBrandId;
        if (!removeFromExistingBrand && hasExistingBrand) {
          continue;
        }

        await _repository.updateItem(
          itemId,
          UpdateItemRequest(
            brandId: apiBrandId,
            clearBrand: apiBrandId == null,
          ),
        );
      }
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<void> moveItemsToCategory({
    required List<String> itemIds,
    required String categoryId,
    required bool removeFromExistingCategory,
  }) async {
    final apiCategoryId = CategoryMapper.toApiCategoryId(categoryId);
    try {
      for (final itemId in itemIds) {
        final item = await getItem(itemId);
        final hasExistingCategory =
            item.categoryId != null &&
            item.categoryId != uncategorizedCategoryId;
        if (!removeFromExistingCategory && hasExistingCategory) {
          continue;
        }

        await _repository.updateItem(
          itemId,
          UpdateItemRequest(
            categoryId: apiCategoryId,
            clearCategory: apiCategoryId == null,
          ),
        );
      }
    } on DioException catch (error) {
      InventoryErrorMapper.mapAndThrow(error);
    }
  }

  Future<List<ProductTransaction>> fetchProductTransactions(
    String itemId,
  ) async {
    final movements = await _repository.listLocalMovementsForItem(itemId);
    await _repository.reconcileLocalItemStockFromLedger(itemId);
    return movements.map(MovementMapper.toProductTransaction).toList();
  }

  /// Sum of signed movement deltas for an item (matches transaction ledger).
  Future<double> ledgerStockQuantityForItem(String itemId) async {
    final movements = await _repository.listLocalMovementsForItem(itemId);
    return movements.fold<double>(
      0,
      (sum, movement) => sum + (double.tryParse(movement.quantityDelta) ?? 0),
    );
  }

  List<InventoryCategory> withUncategorizedCategory({
    required List<InventoryCategory> categories,
    required List<InventoryItem> items,
  }) {
    return CategoryMapper.withSyncedItemCounts(
      categories: categories,
      items: items,
    );
  }

  InventoryUnit? _resolveUnit(String? unitId, List<InventoryUnit> units) {
    if (unitId == null) return null;
    for (final unit in units) {
      if (unit.id == unitId) return unit;
    }
    return null;
  }

  double? _parseDecimal(String? value) {
    if (value == null || value.isEmpty) return null;
    return double.tryParse(value);
  }

  String _formatDecimal(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value.toStringAsFixed(4);
  }

  Future<List<T>> _fetchAllPages<T>({
    required Future<(List<T>, int)> Function(int page) fetchPage,
  }) async {
    final all = <T>[];
    var page = 1;
    var total = 0;

    do {
      final (batch, batchTotal) = await fetchPage(page);
      all.addAll(batch);
      total = batchTotal;
      page++;
    } while (all.length < total);

    return all;
  }
}

/// Result of a bulk grid save: which rows saved and why the others did not.
class BulkRowUpdateOutcome {
  const BulkRowUpdateOutcome(this.updatedIds, this.failures);

  final List<String> updatedIds;
  final List<String> failures;
}
