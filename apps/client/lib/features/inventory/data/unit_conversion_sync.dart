import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/sync/engine/sync_apply_guard.dart';
import 'package:drift/drift.dart';

/// Applies pull/ack updates for `entity_type: unit_conversions` into Drift.
class UnitConversionSync {
  UnitConversionSync(this._db);

  final AppDatabase _db;

  Future<void> applyChange({
    required String businessId,
    required String entityId,
    required int syncVersion,
    required DateTime updatedAt,
    required bool isDeleted,
    DateTime? deletedAt,
    String? deviceId,
    Map<String, dynamic>? payload,
  }) async {
    final existing = await (_db.select(
      _db.unitConversionsLocal,
    )..where((t) => t.id.equals(entityId))).getSingleOrNull();

    if (!shouldApplyPullChange(
      incomingSyncVersion: syncVersion,
      existingSyncVersion: existing?.syncVersion,
      isDeleted: isDeleted,
    )) {
      return;
    }

    if (isDeleted) {
      await _db
          .into(_db.unitConversionsLocal)
          .insertOnConflictUpdate(
            UnitConversionsLocalCompanion.insert(
              id: entityId,
              businessId: businessId,
              fromUnitId:
                  existing?.fromUnitId ??
                  _str(payload, 'from_unit_id') ??
                  '',
              toUnitId:
                  existing?.toUnitId ?? _str(payload, 'to_unit_id') ?? '',
              conversionFactor:
                  existing?.conversionFactor ??
                  _str(payload, 'conversion_factor') ??
                  '0',
              syncVersion: Value(syncVersion),
              createdAt: (existing?.createdAt ?? updatedAt).toUtc(),
              updatedAt: updatedAt.toUtc(),
              deletedAt: Value((deletedAt ?? updatedAt).toUtc()),
              isDeleted: const Value(true),
              deviceId: Value(deviceId),
            ),
          );
      return;
    }

    final fromUnitId = _str(payload, 'from_unit_id');
    final toUnitId = _str(payload, 'to_unit_id');
    final factor = _str(payload, 'conversion_factor');
    await _db
        .into(_db.unitConversionsLocal)
        .insertOnConflictUpdate(
          UnitConversionsLocalCompanion.insert(
            id: entityId,
            businessId: businessId,
            fromUnitId: (fromUnitId != null && fromUnitId.isNotEmpty)
                ? fromUnitId
                : (existing?.fromUnitId ?? ''),
            toUnitId: (toUnitId != null && toUnitId.isNotEmpty)
                ? toUnitId
                : (existing?.toUnitId ?? ''),
            conversionFactor: (factor != null && factor.isNotEmpty)
                ? factor
                : (existing?.conversionFactor ?? '0'),
            syncVersion: Value(syncVersion),
            createdAt: (existing?.createdAt ?? updatedAt).toUtc(),
            updatedAt: updatedAt.toUtc(),
            isDeleted: const Value(false),
            deletedAt: const Value(null),
            deviceId: Value(deviceId),
          ),
        );
  }

  Future<void> updateAckMeta({
    required String entityId,
    required int syncVersion,
    required DateTime updatedAt,
    String? deviceId,
  }) {
    return (_db.update(
      _db.unitConversionsLocal,
    )..where((t) => t.id.equals(entityId))).write(
      UnitConversionsLocalCompanion(
        syncVersion: Value(syncVersion),
        updatedAt: Value(updatedAt.toUtc()),
        deviceId: deviceId == null ? const Value.absent() : Value(deviceId),
      ),
    );
  }

  static String? _str(Map<String, dynamic>? payload, String key) {
    final value = payload?[key];
    if (value == null) return null;
    return value.toString();
  }
}
