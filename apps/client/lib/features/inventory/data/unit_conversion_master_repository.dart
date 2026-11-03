import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/inventory/data/inventory_remote_data_source.dart';
import 'package:billing_baba/features/inventory/data/unit_conversion_local_source.dart';
import 'package:billing_baba/features/inventory/data/unit_local_source.dart';
import 'package:billing_baba/features/inventory/models/dto/pagination_meta_dto.dart';
import 'package:billing_baba/features/inventory/models/dto/unit_conversion_dto.dart';
import 'package:billing_baba/features/inventory/models/requests/unit_requests.dart';
import 'package:uuid/uuid.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';

const _uuid = Uuid();
const _unitConversionsEntity = 'unit_conversions';

class UnitConversionConflictException implements Exception {
  UnitConversionConflictException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Local-first unit conversion writes + SyncQueue enqueue.
class UnitConversionMasterRepository {
  UnitConversionMasterRepository({
    required UnitConversionLocalSource local,
    required UnitLocalSource unitsLocal,
    required SyncQueue syncQueue,
    required InventoryRemoteDataSource remote,
    required String Function() businessIdReader,
    String? Function()? deviceIdReader,
  }) : _local = local,
       _unitsLocal = unitsLocal,
       _syncQueue = syncQueue,
       _remote = remote,
       _businessIdReader = businessIdReader,
       _deviceIdReader = deviceIdReader;

  final UnitConversionLocalSource _local;
  final UnitLocalSource _unitsLocal;
  final SyncQueue _syncQueue;
  final InventoryRemoteDataSource _remote;
  final String Function() _businessIdReader;
  final String? Function()? _deviceIdReader;

  String _requireBusinessId() {
    final id = _businessIdReader().trim();
    if (id.isEmpty) {
      throw StateError('No business selected for unit conversion operations');
    }
    return id;
  }

  Future<String?> _unitName(String unitId) async {
    final row = await _unitsLocal.getById(unitId);
    if (row == null || row.isDeleted) return null;
    return row.name;
  }

  Future<List<UnitConversionDto>> listForFromUnit(String fromUnitId) async {
    assertLicensedMutation();
    final businessId = _requireBusinessId();
    return _local.listForFromUnit(
      businessId: businessId,
      fromUnitId: fromUnitId,
      unitNameResolver: _unitName,
    );
  }

  Future<PaginatedUnitConversionsDto> list(UnitConversionListQuery query) async {
    assertLicensedMutation();
    final businessId = _requireBusinessId();
    final all = await _local.listFiltered(
      businessId: businessId,
      fromUnitId: query.fromUnitId,
      toUnitId: query.toUnitId,
      unitNameResolver: _unitName,
    );
    final start = (query.page - 1) * query.limit;
    final pageItems = start >= all.length
        ? <UnitConversionDto>[]
        : all.skip(start).take(query.limit).toList();
    return PaginatedUnitConversionsDto(
      conversions: pageItems,
      meta: PaginationMetaDto(
        page: query.page,
        limit: query.limit,
        total: all.length,
      ),
    );
  }

  Future<UnitConversionDto> create(CreateUnitConversionRequest request) async {
    assertLicensedMutation();
    final businessId = _requireBusinessId();
    final fromUnitId = request.fromUnitId.trim();
    final toUnitId = request.toUnitId.trim();
    if (fromUnitId == toUnitId) {
      throw UnitConversionConflictException(
        'Base and secondary units must be different',
      );
    }

    final existing = await _local.findActivePair(
      businessId: businessId,
      fromUnitId: fromUnitId,
      toUnitId: toUnitId,
    );
    if (existing != null) {
      throw UnitConversionConflictException(
        'A conversion for this unit pair already exists',
      );
    }

    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final factor = request.conversionFactor.trim();
    await _local.upsertRow(
      id: id,
      businessId: businessId,
      fromUnitId: fromUnitId,
      toUnitId: toUnitId,
      conversionFactor: factor,
      syncVersion: 0,
      createdAt: now,
      updatedAt: now,
      deviceId: _deviceIdReader?.call(),
    );
    await _syncQueue.enqueueRowMutation(
      businessId: businessId,
      deviceId: _deviceIdReader?.call(),
      entityType: _unitConversionsEntity,
      entityId: id,
      operation: SyncQueueOperation.create,
      payload: {
        'from_unit_id': fromUnitId,
        'to_unit_id': toUnitId,
        'conversion_factor': factor,
      },
      clientUpdatedAt: now,
    );

    final created = await _local.listFiltered(
      businessId: businessId,
      fromUnitId: fromUnitId,
      toUnitId: toUnitId,
      unitNameResolver: _unitName,
    );
    return created.firstWhere((c) => c.id == id);
  }

  Future<UnitConversionDto> update(
    String id,
    UpdateUnitConversionRequest request,
  ) async {
    assertLicensedMutation();
    final businessId = _requireBusinessId();
    final existing = await _local.getById(id);
    if (existing == null || existing.isDeleted) {
      throw StateError('Unit conversion not found locally');
    }

    final now = DateTime.now().toUtc();
    final fromUnitId = request.fromUnitId ?? existing.fromUnitId;
    final toUnitId = request.toUnitId ?? existing.toUnitId;
    final factor = request.conversionFactor?.trim() ?? existing.conversionFactor;

    if (fromUnitId != existing.fromUnitId || toUnitId != existing.toUnitId) {
      final duplicate = await _local.findActivePair(
        businessId: businessId,
        fromUnitId: fromUnitId,
        toUnitId: toUnitId,
      );
      if (duplicate != null && duplicate.id != id) {
        throw UnitConversionConflictException(
          'A conversion for this unit pair already exists',
        );
      }
    }

    await _local.upsertRow(
      id: id,
      businessId: businessId,
      fromUnitId: fromUnitId,
      toUnitId: toUnitId,
      conversionFactor: factor,
      syncVersion: existing.syncVersion,
      createdAt: existing.createdAt,
      updatedAt: now,
      deviceId: _deviceIdReader?.call() ?? existing.deviceId,
    );
    await _syncQueue.enqueueRowMutation(
      businessId: businessId,
      deviceId: _deviceIdReader?.call(),
      entityType: _unitConversionsEntity,
      entityId: id,
      operation: SyncQueueOperation.update,
      payload: {
        if (request.fromUnitId != null) 'from_unit_id': fromUnitId,
        if (request.toUnitId != null) 'to_unit_id': toUnitId,
        if (request.conversionFactor != null) 'conversion_factor': factor,
      },
      baseSyncVersion: existing.syncVersion,
      clientUpdatedAt: now,
    );

    final updated = await _local.listFiltered(
      businessId: businessId,
      fromUnitId: fromUnitId,
      toUnitId: toUnitId,
      unitNameResolver: _unitName,
    );
    return updated.firstWhere((c) => c.id == id);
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
      entityType: _unitConversionsEntity,
      entityId: id,
      operation: SyncQueueOperation.delete,
      payload: const {},
      baseSyncVersion: existing.syncVersion,
      clientUpdatedAt: now,
    );
  }

  /// Best-effort pull when local store is empty (multi-device).
  Future<void> hydrateFromRemoteIfEmpty() async {
    assertLicensedMutation();
    final businessId = _requireBusinessId();
    final sample = await _local.listFiltered(
      businessId: businessId,
      unitNameResolver: _unitName,
    );
    if (sample.isNotEmpty) return;

    try {
      var page = 1;
      while (true) {
        final response = await _remote.listUnitConversions(
          UnitConversionListQuery(page: page, limit: 100),
        );
        for (final conversion in response.conversions) {
          final created =
              DateTime.tryParse(conversion.createdAt)?.toUtc() ??
              DateTime.now().toUtc();
          final updated =
              DateTime.tryParse(conversion.updatedAt)?.toUtc() ?? created;
          await _local.upsertRow(
            id: conversion.id,
            businessId: businessId,
            fromUnitId: conversion.fromUnitId,
            toUnitId: conversion.toUnitId,
            conversionFactor: conversion.conversionFactor,
            syncVersion: 0,
            createdAt: created,
            updatedAt: updated,
          );
        }
        if (response.conversions.length < 100) break;
        if (page * 100 >= response.meta.total) break;
        page += 1;
      }
    } on Object {
      // Offline — keep local-only data.
    }
  }
}
