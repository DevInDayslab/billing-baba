import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/inventory/models/dto/item_dto.dart';
import 'package:billing_baba/features/inventory/models/dto/item_location_dto.dart';
import 'package:billing_baba/features/inventory/models/dto/item_summary_dto.dart';
import 'package:billing_baba/features/inventory/models/item_location_model.dart';
import 'package:billing_baba/features/inventory/models/requests/item_requests.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class ItemLocationLocalSource {
  ItemLocationLocalSource(this._db);

  final AppDatabase _db;

  Future<List<ItemLocationModel>> listForItem({
    required String businessId,
    required String itemId,
  }) async {
    final rows =
        await (_db.select(_db.itemLocationsLocal)
              ..where(
                (t) =>
                    t.businessId.equals(businessId) &
                    t.itemId.equals(itemId) &
                    t.isDeleted.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();
    return rows.map(_toModel).toList();
  }

  Future<ItemLocationModel?> findForGodown({
    required String businessId,
    required String itemId,
    required String godownId,
  }) async {
    final row =
        await (_db.select(_db.itemLocationsLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.itemId.equals(itemId) &
                  t.godownId.equals(godownId) &
                  t.isDeleted.equals(false),
            ))
            .getSingleOrNull();
    return row == null ? null : _toModel(row);
  }

  Future<ItemDetailDto> enrichDetail({
    required String businessId,
    required ItemDetailDto detail,
  }) async {
    final locations = await listForItem(
      businessId: businessId,
      itemId: detail.id,
    );
    if (locations.isEmpty) return detail;
    return detail.copyWith(
      locations: locations
          .map(
            (location) => ItemLocationSummaryDto(
              id: location.id,
              godownId: location.godownId,
              rack: location.rack,
              shelf: location.shelf,
            ),
          )
          .toList(),
    );
  }

  Future<ItemLocationModel> upsertFromRequest({
    required String businessId,
    required String itemId,
    required CreateItemLocationRequest location,
    required DateTime at,
    String? deviceId,
  }) async {
    final existing = await findForGodown(
      businessId: businessId,
      itemId: itemId,
      godownId: location.godownId,
    );
    final id = existing?.id ?? _uuid.v4();
    final existingRow = await (_db.select(
      _db.itemLocationsLocal,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    final createdAt = existingRow?.createdAt ?? at;
    await _db
        .into(_db.itemLocationsLocal)
        .insertOnConflictUpdate(
          ItemLocationsLocalCompanion.insert(
            id: id,
            businessId: businessId,
            itemId: itemId,
            godownId: location.godownId,
            rack: Value(_emptyToNull(location.rack)),
            shelf: Value(_emptyToNull(location.shelf)),
            photoUrl: Value(existing?.photoUrl),
            photoTakenAt: Value(existing?.photoTakenAt),
            syncVersion: const Value(0),
            isDeleted: const Value(false),
            createdAt: createdAt,
            updatedAt: at,
            deviceId: Value(deviceId),
          ),
        );
    return (await findForGodown(
      businessId: businessId,
      itemId: itemId,
      godownId: location.godownId,
    ))!;
  }

  Future<void> mergeFromRemoteDtos({
    required String businessId,
    required List<ItemLocationDto> remote,
  }) async {
    if (remote.isEmpty) return;
    final now = DateTime.now().toUtc();
    await _db.transaction(() async {
      for (final dto in remote) {
        final existing = await findForGodown(
          businessId: businessId,
          itemId: dto.itemId,
          godownId: dto.godownId,
        );
        if (existing != null && existing.id != dto.id) {
          await (_db.delete(
            _db.itemLocationsLocal,
          )..where((t) => t.id.equals(existing.id))).go();
        }
        final created =
            DateTime.tryParse(dto.createdAt)?.toUtc() ??
            existing?.updatedAt ??
            now;
        final updated = DateTime.tryParse(dto.updatedAt)?.toUtc() ?? now;
        await _db
            .into(_db.itemLocationsLocal)
            .insertOnConflictUpdate(
              ItemLocationsLocalCompanion.insert(
                id: dto.id,
                businessId: businessId,
                itemId: dto.itemId,
                godownId: dto.godownId,
                rack: Value(_emptyToNull(dto.rack)),
                shelf: Value(_emptyToNull(dto.shelf)),
                photoUrl: Value(_emptyToNull(dto.photoUrl)),
                photoTakenAt: Value(
                  dto.photoTakenAt == null
                      ? null
                      : DateTime.tryParse(dto.photoTakenAt!)?.toUtc(),
                ),
                syncVersion: const Value(0),
                isDeleted: const Value(false),
                createdAt: created,
                updatedAt: updated,
              ),
            );
      }
    });
  }

  Future<void> upsertFromDetailSummaries({
    required String businessId,
    required String itemId,
    required List<ItemLocationSummaryDto> summaries,
    required DateTime at,
  }) async {
    if (summaries.isEmpty) return;
    for (final summary in summaries) {
      await _db
          .into(_db.itemLocationsLocal)
          .insertOnConflictUpdate(
            ItemLocationsLocalCompanion.insert(
              id: summary.id,
              businessId: businessId,
              itemId: itemId,
              godownId: summary.godownId,
              rack: Value(_emptyToNull(summary.rack)),
              shelf: Value(_emptyToNull(summary.shelf)),
              syncVersion: const Value(0),
              isDeleted: const Value(false),
              createdAt: at,
              updatedAt: at,
            ),
          );
    }
  }

  Future<void> patchPhoto({
    required String locationId,
    required String? photoUrl,
    DateTime? photoTakenAt,
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(
      _db.itemLocationsLocal,
    )..where((t) => t.id.equals(locationId))).write(
      ItemLocationsLocalCompanion(
        photoUrl: Value(_emptyToNull(photoUrl)),
        photoTakenAt: Value(photoTakenAt?.toUtc()),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> patchRackShelf({
    required String locationId,
    String? rack,
    String? shelf,
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(
      _db.itemLocationsLocal,
    )..where((t) => t.id.equals(locationId))).write(
      ItemLocationsLocalCompanion(
        rack: rack == null ? const Value.absent() : Value(_emptyToNull(rack)),
        shelf: shelf == null
            ? const Value.absent()
            : Value(_emptyToNull(shelf)),
        updatedAt: Value(now),
      ),
    );
  }

  ItemLocationModel _toModel(ItemLocationTableData row) {
    return ItemLocationModel(
      id: row.id,
      itemId: row.itemId,
      godownId: row.godownId,
      updatedAt: row.updatedAt,
      rack: row.rack,
      shelf: row.shelf,
      photoUrl: row.photoUrl,
      photoTakenAt: row.photoTakenAt,
    );
  }

  ItemLocationDto toDto(ItemLocationModel model) {
    return ItemLocationDto(
      id: model.id,
      itemId: model.itemId,
      godownId: model.godownId,
      rack: model.rack,
      shelf: model.shelf,
      photoUrl: model.photoUrl,
      photoTakenAt: model.photoTakenAt?.toUtc().toIso8601String(),
      createdAt: model.updatedAt.toUtc().toIso8601String(),
      updatedAt: model.updatedAt.toUtc().toIso8601String(),
    );
  }

  static String? _emptyToNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
