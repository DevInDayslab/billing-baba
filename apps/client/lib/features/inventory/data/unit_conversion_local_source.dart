import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/inventory/models/dto/unit_conversion_dto.dart';
import 'package:billing_baba/features/inventory/utils/unit_conversion_label.dart';
import 'package:drift/drift.dart';

class UnitConversionLocalSource {
  UnitConversionLocalSource(this._db);

  final AppDatabase _db;

  Future<UnitConversionTableData?> getById(String id) {
    return (_db.select(
      _db.unitConversionsLocal,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<UnitConversionTableData?> findActivePair({
    required String businessId,
    required String fromUnitId,
    required String toUnitId,
  }) async {
    final rows =
        await (_db.select(_db.unitConversionsLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.isDeleted.equals(false) &
                  t.fromUnitId.equals(fromUnitId) &
                  t.toUnitId.equals(toUnitId),
            ))
            .get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<UnitConversionDto>> listForFromUnit({
    required String businessId,
    required String fromUnitId,
    required Future<String?> unitNameResolver(String unitId),
  }) async {
    final rows =
        await (_db.select(_db.unitConversionsLocal)
              ..where(
                (t) =>
                    t.businessId.equals(businessId) &
                    t.isDeleted.equals(false) &
                    t.fromUnitId.equals(fromUnitId),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();

    final result = <UnitConversionDto>[];
    for (final row in rows) {
      final fromName =
          await unitNameResolver(row.fromUnitId) ?? row.fromUnitId;
      final toName = await unitNameResolver(row.toUnitId) ?? row.toUnitId;
      final factor = double.tryParse(row.conversionFactor) ?? 0;
      result.add(
        UnitConversionDto(
          id: row.id,
          fromUnitId: row.fromUnitId,
          toUnitId: row.toUnitId,
          conversionFactor: row.conversionFactor,
          label: formatUnitConversionLabel(
            baseFullName: fromName,
            secondaryFullName: toName,
            factor: factor,
          ),
          createdAt: row.createdAt.toUtc().toIso8601String(),
          updatedAt: row.updatedAt.toUtc().toIso8601String(),
          fromUnitName: fromName,
          toUnitName: toName,
        ),
      );
    }
    return result;
  }

  Future<List<UnitConversionDto>> listFiltered({
    required String businessId,
    String? fromUnitId,
    String? toUnitId,
    required Future<String?> unitNameResolver(String unitId),
  }) async {
    final rows =
        await (_db.select(_db.unitConversionsLocal)..where(
              (t) {
                var clause =
                    t.businessId.equals(businessId) &
                    t.isDeleted.equals(false);
                if (fromUnitId != null) {
                  clause = clause & t.fromUnitId.equals(fromUnitId);
                }
                if (toUnitId != null) {
                  clause = clause & t.toUnitId.equals(toUnitId);
                }
                return clause;
              },
            ))
            .get();
    final result = <UnitConversionDto>[];
    for (final row in rows) {
      final fromName =
          await unitNameResolver(row.fromUnitId) ?? row.fromUnitId;
      final toName = await unitNameResolver(row.toUnitId) ?? row.toUnitId;
      final factor = double.tryParse(row.conversionFactor) ?? 0;
      result.add(
        UnitConversionDto(
          id: row.id,
          fromUnitId: row.fromUnitId,
          toUnitId: row.toUnitId,
          conversionFactor: row.conversionFactor,
          label: formatUnitConversionLabel(
            baseFullName: fromName,
            secondaryFullName: toName,
            factor: factor,
          ),
          createdAt: row.createdAt.toUtc().toIso8601String(),
          updatedAt: row.updatedAt.toUtc().toIso8601String(),
          fromUnitName: fromName,
          toUnitName: toName,
        ),
      );
    }
    return result;
  }

  Future<void> upsertRow({
    required String id,
    required String businessId,
    required String fromUnitId,
    required String toUnitId,
    required String conversionFactor,
    required int syncVersion,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? deletedAt,
    bool isDeleted = false,
    String? deviceId,
  }) {
    return _db
        .into(_db.unitConversionsLocal)
        .insertOnConflictUpdate(
          UnitConversionsLocalCompanion.insert(
            id: id,
            businessId: businessId,
            fromUnitId: fromUnitId,
            toUnitId: toUnitId,
            conversionFactor: conversionFactor,
            syncVersion: Value(syncVersion),
            createdAt: createdAt.toUtc(),
            updatedAt: updatedAt.toUtc(),
            deletedAt: Value(deletedAt?.toUtc()),
            isDeleted: Value(isDeleted),
            deviceId: Value(deviceId),
          ),
        );
  }

  Future<void> softDelete({
    required String id,
    required DateTime deletedAt,
  }) async {
    await (_db.update(
      _db.unitConversionsLocal,
    )..where((t) => t.id.equals(id))).write(
      UnitConversionsLocalCompanion(
        isDeleted: const Value(true),
        deletedAt: Value(deletedAt.toUtc()),
        updatedAt: Value(deletedAt.toUtc()),
      ),
    );
  }
}
