import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// Stable UUID for a built-in catalog unit (same on every device).
String stableCatalogUnitId(String seedKey) {
  return _uuid.v5(Namespace.url.value, 'billing-baba.catalog-unit.$seedKey');
}

/// Legacy slug ids used before catalog units were assigned stable UUIDs.
const legacyCatalogUnitIds = <String>{
  'bags',
  'bottles',
  'box',
  'bundles',
  'cans',
  'cartons',
  'cubic_meter',
  'day',
  'dozens',
  'grammes',
  'hour',
  'kilograms',
  'kilometer',
  'litre',
  'meters',
  'mililitre',
  'numbers',
  'packs',
  'pairs',
  'pcs',
  'quintal',
  'rolls',
  'service',
  'set',
  'square_feet',
  'square_meters',
  'tablets',
  'ton',
  'unit',
};

/// Stable ids for Vyapar-style default units (offline seed + UI catalog).
class DefaultInventoryUnitSeed {
  const DefaultInventoryUnitSeed({
    required this.key,
    required this.fullName,
    required this.shortName,
  });

  final String key;
  final String fullName;
  final String shortName;

  String get id => stableCatalogUnitId(key);
}

/// Vyapar default unit list (FULLNAME / SHORTNAME), alphabetical by full name.
const defaultInventoryUnitSeeds = <DefaultInventoryUnitSeed>[
  DefaultInventoryUnitSeed(key: 'bags', fullName: 'BAGS', shortName: 'Bag'),
  DefaultInventoryUnitSeed(
    key: 'bottles',
    fullName: 'BOTTLES',
    shortName: 'Btl',
  ),
  DefaultInventoryUnitSeed(key: 'box', fullName: 'BOX', shortName: 'Box'),
  DefaultInventoryUnitSeed(
    key: 'bundles',
    fullName: 'BUNDLES',
    shortName: 'Bdl',
  ),
  DefaultInventoryUnitSeed(key: 'cans', fullName: 'CANS', shortName: 'Can'),
  DefaultInventoryUnitSeed(
    key: 'cartons',
    fullName: 'CARTONS',
    shortName: 'Ctn',
  ),
  DefaultInventoryUnitSeed(
    key: 'cubic_meter',
    fullName: 'CUBIC METER',
    shortName: 'Mtq',
  ),
  DefaultInventoryUnitSeed(key: 'day', fullName: 'DAY', shortName: 'Day'),
  DefaultInventoryUnitSeed(key: 'dozens', fullName: 'DOZENS', shortName: 'Dzn'),
  DefaultInventoryUnitSeed(
    key: 'grammes',
    fullName: 'GRAMMES',
    shortName: 'Gm',
  ),
  DefaultInventoryUnitSeed(key: 'hour', fullName: 'HOUR', shortName: 'Hur'),
  DefaultInventoryUnitSeed(
    key: 'kilograms',
    fullName: 'KILOGRAMS',
    shortName: 'Kg',
  ),
  DefaultInventoryUnitSeed(
    key: 'kilometer',
    fullName: 'KILOMETER',
    shortName: 'Kmt',
  ),
  DefaultInventoryUnitSeed(key: 'litre', fullName: 'LITRE', shortName: 'Ltr'),
  DefaultInventoryUnitSeed(key: 'meters', fullName: 'METERS', shortName: 'Mtr'),
  DefaultInventoryUnitSeed(
    key: 'mililitre',
    fullName: 'MILILITRE',
    shortName: 'Ml',
  ),
  DefaultInventoryUnitSeed(
    key: 'numbers',
    fullName: 'NUMBERS',
    shortName: 'Nos',
  ),
  DefaultInventoryUnitSeed(key: 'packs', fullName: 'PACKS', shortName: 'Pac'),
  DefaultInventoryUnitSeed(key: 'pairs', fullName: 'PAIRS', shortName: 'Prs'),
  DefaultInventoryUnitSeed(key: 'pcs', fullName: 'PIECES', shortName: 'Pcs'),
  DefaultInventoryUnitSeed(
    key: 'quintal',
    fullName: 'QUINTAL',
    shortName: 'Qtl',
  ),
  DefaultInventoryUnitSeed(key: 'rolls', fullName: 'ROLLS', shortName: 'Rol'),
  DefaultInventoryUnitSeed(
    key: 'service',
    fullName: 'SERVICE',
    shortName: 'Ser',
  ),
  DefaultInventoryUnitSeed(key: 'set', fullName: 'SET', shortName: 'Set'),
  DefaultInventoryUnitSeed(
    key: 'square_feet',
    fullName: 'SQUARE FEET',
    shortName: 'Sqf',
  ),
  DefaultInventoryUnitSeed(
    key: 'square_meters',
    fullName: 'SQUARE METERS',
    shortName: 'Sqm',
  ),
  DefaultInventoryUnitSeed(
    key: 'tablets',
    fullName: 'TABLETS',
    shortName: 'Tbs',
  ),
  DefaultInventoryUnitSeed(
    key: 'ton',
    fullName: 'TON / METRIC TON',
    shortName: 'Ton',
  ),
  DefaultInventoryUnitSeed(key: 'unit', fullName: 'UNIT', shortName: 'Unit'),
];

String? legacyCatalogUnitIdToStableId(String legacyId) {
  for (final seed in defaultInventoryUnitSeeds) {
    if (seed.key == legacyId) return seed.id;
  }
  return null;
}

/// Demo catalog units for loading / empty API fallback.
List<InventoryUnit> catalogInventoryUnits() {
  return [
    for (final seed in defaultInventoryUnitSeeds)
      InventoryUnit(
        id: seed.id,
        fullName: seed.fullName,
        shortName: seed.shortName,
        isSystem: true,
      ),
  ];
}

/// Ensures predefined units appear even when the local/API catalog is partial.
List<InventoryUnit> mergeUnitsWithCatalogDefaults(List<InventoryUnit> units) {
  if (units.isEmpty) return catalogInventoryUnits();

  final seenShortNames = <String>{
    for (final unit in units) unit.shortName.toLowerCase(),
  };
  final merged = List<InventoryUnit>.from(units);
  for (final catalogUnit in catalogInventoryUnits()) {
    final key = catalogUnit.shortName.toLowerCase();
    if (seenShortNames.add(key)) {
      merged.add(catalogUnit);
    }
  }
  merged.sort(
    (a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()),
  );
  return merged;
}
