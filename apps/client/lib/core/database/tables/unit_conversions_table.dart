import 'package:drift/drift.dart';

/// Local mirror of Postgres `unit_conversions`.
@DataClassName('UnitConversionTableData')
class UnitConversionsLocal extends Table {
  @override
  String get tableName => 'unit_conversions_local';

  TextColumn get id => text()();
  TextColumn get businessId => text()();
  TextColumn get fromUnitId => text()();
  TextColumn get toUnitId => text()();
  TextColumn get conversionFactor => text()();
  IntColumn get syncVersion => integer().withDefault(const Constant(0))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get deviceId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
