import 'package:billing_baba/features/inventory/application/inventory_stock_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('InventoryStockCalculator.resolveStockValue', () {
    test('uses weighted stock levels when present', () {
      expect(
        InventoryStockCalculator.resolveStockValue(
          quantity: 120,
          stockValueFromLevels: 6600,
          purchasePrice: 10,
        ),
        6600,
      );
    });

    test('falls back to quantity × purchase price like Vyapar reports', () {
      expect(
        InventoryStockCalculator.resolveStockValue(
          quantity: 120,
          stockValueFromLevels: 0,
          itemStockValue: 0,
          purchasePrice: 55,
        ),
        6600,
      );
    });

    test('ignores zero item stock value and uses purchase fallback', () {
      expect(
        InventoryStockCalculator.resolveStockValue(
          quantity: 10,
          itemStockValue: 0,
          purchasePrice: 40,
        ),
        400,
      );
    });
  });
}
