import 'package:billing_baba/features/inventory/default_inventory_units.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('catalog unit ids are stable UUIDs', () {
    final bags = defaultInventoryUnitSeeds.firstWhere((u) => u.key == 'bags');
    expect(bags.id, stableCatalogUnitId('bags'));
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      ).hasMatch(bags.id),
      isTrue,
    );
  });

  test('defaultInventoryUnitSeeds matches Vyapar catalog', () {
    expect(defaultInventoryUnitSeeds.length, 29);
    final shortNames = defaultInventoryUnitSeeds
        .map((u) => u.shortName.toLowerCase())
        .toSet();
    expect(shortNames.length, 29);
    expect(shortNames, containsAll(['bag', 'mtq', 'nos', 'ser', 'ton']));
  });

  group('mergeUnitsWithCatalogDefaults', () {
    test('returns full catalog when remote list is empty', () {
      final merged = mergeUnitsWithCatalogDefaults(const []);
      expect(merged.length, defaultInventoryUnitSeeds.length);
      expect(
        merged.map((u) => u.shortName.toLowerCase()).toSet(),
        contains('pcs'),
      );
    });

    test('adds missing predefined units by short name', () {
      const custom = InventoryUnit(
        id: 'uuid-custom',
        fullName: 'CUSTOM',
        shortName: 'Cus',
      );
      final merged = mergeUnitsWithCatalogDefaults([custom]);
      expect(merged.length, defaultInventoryUnitSeeds.length + 1);
      expect(merged.any((u) => u.shortName.toLowerCase() == 'pcs'), isTrue);
      expect(merged.any((u) => u.id == 'uuid-custom'), isTrue);
    });
  });
}
