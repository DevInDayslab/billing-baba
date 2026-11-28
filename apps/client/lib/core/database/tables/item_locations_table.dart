import 'package:drift/drift.dart';

/// Local mirror of server `item_locations` for offline-first rack/shelf UI.
@DataClassName('ItemLocationTableData')
class ItemLocationsLocal extends Table {
  @override
  String get tableName => 'item_locations_local';

  TextColumn get id => text()();
  TextColumn get businessId => text()();
  TextColumn get itemId => text()();
  TextColumn get godownId => text()();
  TextColumn get rack => text().nullable()();
  TextColumn get shelf => text().nullable()();
  TextColumn get photoUrl => text().nullable()();
  DateTimeColumn get photoTakenAt => dateTime().nullable()();
  IntColumn get syncVersion => integer().withDefault(const Constant(0))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get deviceId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
