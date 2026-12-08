import 'dart:async';
import 'dart:convert';

import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_remote_data_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_stock_local_data_source.dart';
import 'package:billing_baba/features/inventory/data/item_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_location_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_opening_stock_local_applier.dart';
import 'package:billing_baba/features/inventory/models/dto/item_dto.dart';
import 'package:billing_baba/features/inventory/models/dto/pagination_meta_dto.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/requests/item_requests.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();
const _itemsEntity = 'items';

/// Local-first item master writes + SyncQueue enqueue (Parties pattern).
class ItemMasterRepository {
  ItemMasterRepository({
    required this._local,
    required this._syncQueue,
    required this._remote,
    required this._businessIdReader,
    required InventoryStockLocalDataSource stockLocal,
    required GodownLocalSource godowns,
    required ItemLocationLocalSource itemLocations,
    this._deviceIdReader,
  }) : _openingStock = ItemOpeningStockLocalApplier(
         stockLocal: stockLocal,
         godowns: godowns,
       ),
       _itemLocations = itemLocations;

  final ItemLocalSource _local;
  final SyncQueue _syncQueue;
  final InventoryRemoteDataSource _remote;
  final String Function() _businessIdReader;
  final String? Function()? _deviceIdReader;
  final ItemOpeningStockLocalApplier _openingStock;
  final ItemLocationLocalSource _itemLocations;

  /// One in-flight hydrate per business so list/watch/warm do not stampede.
  static final Map<String, Future<void>> _hydrateInFlight = {};

  ItemLocalSource get local => _local;

  ItemLocationLocalSource get itemLocations => _itemLocations;

  String _requireBusinessId() {
    final id = _businessIdReader().trim();
    if (id.isEmpty) {
      throw StateError('No business selected for item operations');
    }
    return id;
  }

  /// Whether another active item already uses [name]. Duplicate names are
  /// allowed; callers use this to ask the user before saving one.
  Future<bool> hasActiveNameConflict(
    String name, {
    String? excludeItemId,
  }) async {
    final businessId = _requireBusinessId();
    final conflictId = await _local.findActiveNameConflict(
      businessId,
      name,
      excludeItemId: excludeItemId,
    );
    return conflictId != null;
  }

  Future<PaginatedItemsDto> list(ItemListQuery query) async {
    final businessId = _requireBusinessId();
    await _hydrateIfEmpty(businessId);
    final filter = (
      searchQuery: query.q,
      categoryId: query.categoryId,
      brandId: query.brandId,
      itemType: query.type == null
          ? null
          : (query.type == ItemType.service ? 'service' : 'product'),
    );
    final total = await _local.countActiveFiltered(
      businessId,
      filter: filter,
    );
    final start = (query.page - 1) * query.limit;
    final pageItems = await _local.listActive(
      businessId,
      filter: filter,
      limit: query.limit,
      offset: start,
    );
    return PaginatedItemsDto(
      items: pageItems,
      meta: PaginationMetaDto(
        page: query.page,
        limit: query.limit,
        total: total,
      ),
    );
  }

  ItemLocalFilter _toLocalFilter({
    String? searchQuery,
    ItemType? type,
    String? categoryId,
    String? brandId,
  }) {
    return (
      searchQuery: searchQuery,
      categoryId: categoryId,
      brandId: brandId,
      itemType: type == null
          ? null
          : (type == ItemType.service ? 'service' : 'product'),
    );
  }

  Future<int> countActive({
    String? searchQuery,
    ItemType? type,
    String? categoryId,
    String? brandId,
  }) async {
    final businessId = _requireBusinessId();
    await _hydrateIfEmpty(businessId);
    return _local.countActiveFiltered(
      businessId,
      filter: _toLocalFilter(
        searchQuery: searchQuery,
        type: type,
        categoryId: categoryId,
        brandId: brandId,
      ),
    );
  }

  Future<List<ItemListDto>> listPage({
    required int limit,
    required int offset,
    String? searchQuery,
    ItemType? type,
    String? categoryId,
    String? brandId,
  }) async {
    final businessId = _requireBusinessId();
    await _hydrateIfEmpty(businessId);
    return _local.listActive(
      businessId,
      filter: _toLocalFilter(
        searchQuery: searchQuery,
        type: type,
        categoryId: categoryId,
        brandId: brandId,
      ),
      limit: limit,
      offset: offset,
    );
  }

  Stream<List<ItemListDto>> watchPage({
    required int limit,
    required int offset,
    String? searchQuery,
    ItemType? type,
    String? categoryId,
    String? brandId,
  }) async* {
    final businessId = _requireBusinessId();
    await _hydrateIfEmpty(businessId);
    yield* _local.watchActive(
      businessId,
      filter: _toLocalFilter(
        searchQuery: searchQuery,
        type: type,
        categoryId: categoryId,
        brandId: brandId,
      ),
      limit: limit,
      offset: offset,
    );
  }

  Future<ItemDetailDto?> getActive(String id) async {
    final businessId = _requireBusinessId();
    final local = await _local.getActiveDetail(id);
    if (local != null) {
      return _enrichDetail(businessId, local);
    }
    try {
      final remote = await _remote.getItem(id);
      await _local.upsertFromDetailDto(businessId, remote);
      if (remote.locations.isNotEmpty) {
        await _itemLocations.upsertFromDetailSummaries(
          businessId: businessId,
          itemId: id,
          summaries: remote.locations,
          at: DateTime.now().toUtc(),
        );
      }
      final localDetail = await _local.getActiveDetail(id);
      if (localDetail == null) return remote;
      return _enrichDetail(businessId, localDetail);
    } on Object {
      return null;
    }
  }

  Future<ItemDetailDto> _enrichDetail(
    String businessId,
    ItemDetailDto detail,
  ) async {
    final withOpening = await _openingStock.enrichDetail(
      businessId: businessId,
      detail: detail,
    );
    return _itemLocations.enrichDetail(
      businessId: businessId,
      detail: withOpening,
    );
  }

  Future<ItemDetailDto> create(CreateItemRequest request) async {
    assertLicensedMutation();
    final businessId = _requireBusinessId();
    final row = _rowFromCreate(request);
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await _local.upsertRow(
      id: id,
      businessId: businessId,
      syncVersion: 0,
      createdAt: now,
      updatedAt: now,
      deviceId: _deviceIdReader?.call(),
      name: row.name,
      shortName: row.shortName,
      alias: row.alias,
      searchKeywords: row.searchKeywords,
      description: row.description,
      itemType: row.itemType,
      hasStockTracking: row.hasStockTracking,
      categoryId: row.categoryId,
      subcategoryId: row.subcategoryId,
      brandId: row.brandId,
      hsnCode: row.hsnCode,
      barcode: row.barcode,
      baseUnit: row.baseUnit,
      mrp: row.mrp,
      isMrpOnly: row.isMrpOnly,
      marketPrice: row.marketPrice,
      salePrice: row.salePrice,
      purchasePrice: row.purchasePrice,
      reorderLevel: row.reorderLevel,
      defaultTaxRate: row.defaultTaxRate,
      primaryImageUrl: row.primaryImageUrl,
      customFields: row.customFields,
    );
    await _openingStock.applyOnCreate(
      businessId: businessId,
      itemId: id,
      request: request,
      at: now,
      deviceId: _deviceIdReader?.call(),
    );
    if (request.location != null) {
      await _itemLocations.upsertFromRequest(
        businessId: businessId,
        itemId: id,
        location: request.location!,
        at: now,
        deviceId: _deviceIdReader?.call(),
      );
    }

    await _syncQueue.enqueueRowMutation(
      businessId: businessId,
      deviceId: _deviceIdReader?.call(),
      entityType: _itemsEntity,
      entityId: id,
      operation: SyncQueueOperation.create,
      payload: {
        ..._domainPayload(row),
        ...ItemOpeningStockLocalApplier.openingFieldsFromCreate(request),
      },
      clientUpdatedAt: now,
    );
    final detail = (await _local.getActiveDetail(id))!;
    return _enrichDetail(businessId, detail);
  }

  Future<ItemDetailDto> update(String id, UpdateItemRequest request) async {
    assertLicensedMutation();
    final businessId = _requireBusinessId();
    final existing = await _local.getById(id);
    if (existing == null || existing.isDeleted) {
      throw StateError('Item not found locally');
    }
    final now = DateTime.now().toUtc();
    final baseVersion = existing.syncVersion;
    final merged = _mergeUpdate(existing, request);
    await _local.upsertRow(
      id: id,
      businessId: businessId,
      syncVersion: baseVersion,
      createdAt: existing.createdAt,
      updatedAt: now,
      deviceId: _deviceIdReader?.call() ?? existing.deviceId,
      name: merged.name,
      shortName: merged.shortName,
      alias: merged.alias,
      searchKeywords: merged.searchKeywords,
      description: merged.description,
      itemType: merged.itemType,
      hasStockTracking: merged.hasStockTracking,
      categoryId: merged.categoryId,
      subcategoryId: merged.subcategoryId,
      brandId: merged.brandId,
      hsnCode: merged.hsnCode,
      barcode: merged.barcode,
      baseUnit: merged.baseUnit,
      mrp: merged.mrp,
      isMrpOnly: merged.isMrpOnly,
      marketPrice: merged.marketPrice,
      salePrice: merged.salePrice,
      purchasePrice: merged.purchasePrice,
      reorderLevel: merged.reorderLevel,
      defaultTaxRate: merged.defaultTaxRate,
      primaryImageUrl: merged.primaryImageUrl,
      customFields: merged.customFields,
    );
    await _openingStock.applyOnUpdate(
      businessId: businessId,
      itemId: id,
      request: request,
      hasStockTracking: merged.hasStockTracking,
      baseUnit: merged.baseUnit,
      at: now,
      deviceId: _deviceIdReader?.call(),
    );
    if (request.location != null) {
      await _itemLocations.upsertFromRequest(
        businessId: businessId,
        itemId: id,
        location: request.location!,
        at: now,
        deviceId: _deviceIdReader?.call(),
      );
    }

    await _syncQueue.enqueueRowMutation(
      businessId: businessId,
      deviceId: _deviceIdReader?.call(),
      entityType: _itemsEntity,
      entityId: id,
      operation: SyncQueueOperation.update,
      payload: {
        ..._domainPayload(merged),
        ...ItemOpeningStockLocalApplier.openingFieldsFromUpdate(request),
      },
      baseSyncVersion: baseVersion,
      clientUpdatedAt: now,
    );
    final detail = (await _local.getActiveDetail(id))!;
    return _enrichDetail(businessId, detail);
  }

  Future<void> softDelete(String id) async {
    assertLicensedMutation();
    final businessId = _requireBusinessId();
    final existing = await _local.getById(id);
    if (existing == null || existing.isDeleted) return;
    final now = DateTime.now().toUtc();
    await _local.softDelete(id: id, deletedAt: now);
    await _syncQueue.enqueueRowMutation(
      businessId: businessId,
      deviceId: _deviceIdReader?.call(),
      entityType: _itemsEntity,
      entityId: id,
      operation: SyncQueueOperation.delete,
      payload: const {},
      baseSyncVersion: existing.syncVersion,
      clientUpdatedAt: now,
    );
  }

  /// Pulls the remote catalog into SQLite when local is empty.
  ///
  /// Awaits only the first page so Items/POS can render quickly; remaining
  /// pages continue in the background (API catalogs can be hundreds of rows).
  Future<void> _hydrateIfEmpty(String businessId) async {
    // Offline developer session has no API catalog — don't spam connection errors.
    if (businessId == 'dev-business' || businessId == 'local-business') {
      return;
    }

    final count = await _local.countActive(businessId);
    if (count > 0) return;

    final existing = _hydrateInFlight[businessId];
    if (existing != null) {
      await existing;
      return;
    }

    final future = _runHydrate(businessId);
    _hydrateInFlight[businessId] = future;
    try {
      await future;
    } finally {
      if (identical(_hydrateInFlight[businessId], future)) {
        _hydrateInFlight.remove(businessId);
      }
    }
  }

  Future<void> _runHydrate(String businessId) async {
    try {
      final first = await _remote.listItems(
        const ItemListQuery(page: 1, limit: 100),
      );
      await _upsertHydratePage(businessId, first.items);
      debugPrint(
        '[inventory] hydrated page 1 '
        '(${first.items.length}/${first.meta.total}) for business=$businessId',
      );

      if (first.items.length < 100 || first.items.length >= first.meta.total) {
        return;
      }

      unawaited(_hydrateRemainingPages(businessId, total: first.meta.total));
    } on Object catch (error, stackTrace) {
      debugPrint(
        '[inventory] hydrate failed for business=$businessId: $error\n$stackTrace',
      );
    }
  }

  Future<void> _hydrateRemainingPages(
    String businessId, {
    required int total,
  }) async {
    try {
      var page = 2;
      var upserted = 100;
      while (true) {
        final response = await _remote.listItems(
          ItemListQuery(page: page, limit: 100),
        );
        if (response.items.isEmpty) break;
        await _upsertHydratePage(businessId, response.items);
        upserted += response.items.length;
        if (response.items.length < 100) break;
        if (page * 100 >= total) break;
        page += 1;
      }
      debugPrint(
        '[inventory] background hydrate complete '
        '($upserted items) for business=$businessId',
      );
    } on Object catch (error, stackTrace) {
      debugPrint(
        '[inventory] background hydrate failed for business=$businessId: '
        '$error\n$stackTrace',
      );
    }
  }

  Future<void> _upsertHydratePage(
    String businessId,
    List<ItemListDto> listDtos,
  ) async {
    for (final listDto in listDtos) {
      await _local.upsertFromDetailDto(
        businessId,
        ItemDetailDto(
          id: listDto.id,
          name: listDto.name,
          itemType: listDto.itemType,
          hasStockTracking: listDto.hasStockTracking,
          baseUnit: listDto.baseUnit,
          salePrice: listDto.salePrice,
          purchasePrice: listDto.purchasePrice,
          createdAt: listDto.createdAt,
          updatedAt: listDto.updatedAt,
          shortName: listDto.shortName,
          alias: listDto.alias,
          searchKeywords: listDto.searchKeywords,
          defaultTaxRate: listDto.defaultTaxRate,
          description: listDto.description,
          categoryId: listDto.categoryId,
          subcategoryId: listDto.subcategoryId,
          brandId: listDto.brandId,
          hsnCode: listDto.hsnCode,
          barcode: listDto.barcode,
          mrp: listDto.mrp,
          marketPrice: listDto.marketPrice,
          reorderLevel: listDto.reorderLevel,
          primaryImageUrl: listDto.primaryImageUrl,
          customFields: listDto.customFields,
        ),
      );
    }
  }

  static _ItemFields _rowFromCreate(CreateItemRequest request) {
    return _ItemFields(
      name: Validators.normalizeMasterName(request.name),
      shortName: _emptyToNull(request.shortName),
      alias: _emptyToNull(request.alias),
      searchKeywords:
          request.searchKeywords == null || request.searchKeywords!.isEmpty
          ? null
          : request.searchKeywords!.join(' '),
      description: _emptyToNull(request.description),
      itemType: request.itemType,
      hasStockTracking: request.hasStockTracking,
      categoryId: request.categoryId,
      subcategoryId: request.subcategoryId,
      brandId: request.brandId,
      hsnCode: _emptyToNull(request.hsnCode),
      barcode: _emptyToNull(request.barcode),
      baseUnit: request.baseUnit,
      mrp: request.mrp,
      marketPrice: request.marketPrice,
      salePrice: request.salePrice,
      purchasePrice: request.purchasePrice,
      reorderLevel: request.reorderLevel,
      defaultTaxRate: request.defaultTaxRate,
      primaryImageUrl: request.primaryImageUrl,
      customFields: _encodeCustomFields(request.customFields),
    );
  }

  static _ItemFields _mergeUpdate(
    ItemTableData existing,
    UpdateItemRequest request,
  ) {
    return _ItemFields(
      name: request.name != null
          ? Validators.normalizeMasterName(request.name!)
          : existing.name,
      shortName: request.clearShortName
          ? null
          : (request.shortName ?? existing.shortName),
      alias: request.clearAlias ? null : (request.alias ?? existing.alias),
      searchKeywords: request.clearSearchKeywords
          ? null
          : (request.searchKeywords == null
                ? existing.searchKeywords
                : request.searchKeywords!.join(' ')),
      description: request.description ?? existing.description,
      itemType: request.itemType ?? existing.itemType,
      hasStockTracking: request.hasStockTracking ?? existing.hasStockTracking,
      categoryId: request.clearCategory
          ? null
          : (request.categoryId ?? existing.categoryId),
      subcategoryId: request.clearSubcategory
          ? null
          : (request.subcategoryId ?? existing.subcategoryId),
      brandId: request.clearBrand
          ? null
          : (request.brandId ?? existing.brandId),
      hsnCode: request.hsnCode ?? existing.hsnCode,
      barcode: request.barcode ?? existing.barcode,
      baseUnit: request.baseUnit ?? existing.baseUnit,
      mrp: request.mrp ?? existing.mrp,
      isMrpOnly: existing.isMrpOnly,
      marketPrice: request.marketPrice ?? existing.marketPrice,
      salePrice: request.salePrice ?? existing.salePrice,
      purchasePrice: request.purchasePrice ?? existing.purchasePrice,
      reorderLevel: request.reorderLevel ?? existing.reorderLevel,
      defaultTaxRate: request.clearDefaultTaxRate
          ? null
          : (request.defaultTaxRate ?? existing.defaultTaxRate),
      primaryImageUrl: request.primaryImageUrl ?? existing.primaryImageUrl,
      customFields: request.customFields != null
          ? _encodeCustomFields(request.customFields)
          : existing.customFields,
    );
  }

  static String? _encodeCustomFields(Map<String, String>? fields) {
    if (fields == null || fields.isEmpty) return null;
    return jsonEncode(fields);
  }

  static Map<String, dynamic> _domainPayload(_ItemFields row) {
    return {
      'name': row.name,
      'short_name': row.shortName,
      'alias': row.alias,
      'search_keywords': row.searchKeywords,
      'description': row.description,
      'item_type': row.itemType,
      'has_stock_tracking': row.hasStockTracking,
      'category_id': row.categoryId,
      'subcategory_id': row.subcategoryId,
      'brand_id': row.brandId,
      'hsn_code': row.hsnCode,
      'barcode': row.barcode,
      'base_unit': row.baseUnit,
      'mrp': row.mrp,
      'is_mrp_only': row.isMrpOnly,
      'market_price': row.marketPrice,
      'sale_price': row.salePrice,
      'purchase_price': row.purchasePrice,
      'reorder_level': row.reorderLevel,
      'default_tax_rate': row.defaultTaxRate,
      'primary_image_url': row.primaryImageUrl,
      if (row.customFields != null)
        'custom_fields': jsonDecode(row.customFields!) as Map<String, dynamic>,
    };
  }

  static String? _emptyToNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

class _ItemFields {
  const _ItemFields({
    required this.name,
    required this.itemType,
    required this.hasStockTracking,
    required this.baseUnit,
    required this.salePrice,
    required this.purchasePrice,
    this.shortName,
    this.alias,
    this.searchKeywords,
    this.description,
    this.categoryId,
    this.subcategoryId,
    this.brandId,
    this.hsnCode,
    this.barcode,
    this.mrp,
    this.isMrpOnly = false,
    this.marketPrice,
    this.reorderLevel,
    this.defaultTaxRate,
    this.primaryImageUrl,
    this.customFields,
  });

  final String name;
  final String? shortName;
  final String? alias;
  final String? searchKeywords;
  final String? description;
  final String itemType;
  final bool hasStockTracking;
  final String? categoryId;
  final String? subcategoryId;
  final String? brandId;
  final String? hsnCode;
  final String? barcode;
  final String baseUnit;
  final String? mrp;
  final bool isMrpOnly;
  final String? marketPrice;
  final String salePrice;
  final String purchasePrice;
  final String? reorderLevel;
  final String? defaultTaxRate;
  final String? primaryImageUrl;
  final String? customFields;
}
