import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_parser.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_service.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ImportItemsExcelService.buildPreviewRows', () {
    const parsedRows = [
      ParsedImportExcelRow(
        sheetRowNumber: 2,
        itemName: 'Rice Bag 5kg',
        type: 'product',
        salePrice: '250',
        purchasePrice: '200',
        taxRate: '5',
        unit: 'BAG',
        hsnSac: '1006',
        openingQty: '100',
      ),
    ];

    const units = [
      InventoryUnit(
        id: 'unit-pcs',
        fullName: 'Pieces',
        shortName: 'PCS',
      ),
    ];

    test('marks rows valid when units exist even if excel unit is unknown', () {
      final rows = ImportItemsExcelService.buildPreviewRows(
        parsedRows: parsedRows,
        existingItems: const [],
        units: units,
      );

      expect(rows, hasLength(1));
      expect(rows.first.status, ImportRowStatus.valid);
      expect(rows.first.isSelected, isTrue);
      expect(rows.first.importForm, isNotNull);
      expect(rows.first.importForm!.baseUnitId, 'unit-pcs');
    });

    test('marks rows as error only when units list is empty', () {
      final rows = ImportItemsExcelService.buildPreviewRows(
        parsedRows: parsedRows,
        existingItems: const [],
        units: const [],
      );

      expect(rows, hasLength(1));
      expect(rows.first.status, ImportRowStatus.error);
      expect(rows.first.issueMessage, contains('No units configured'));
    });
  });

  group('duplicate names', () {
    const units = [
      InventoryUnit(id: 'unit-pcs', fullName: 'Pieces', shortName: 'PCS'),
    ];
    const existing = [
      InventoryItem(id: 'item-1', name: 'RICE BAG', type: ItemType.product),
    ];

    ParsedImportExcelRow row(
      int sheetRow,
      String name, {
      String salePrice = '',
      String hsn = '',
      String qty = '',
    }) => ParsedImportExcelRow(
      sheetRowNumber: sheetRow,
      itemName: name,
      type: 'product',
      salePrice: salePrice,
      purchasePrice: '',
      taxRate: '',
      unit: 'PCS',
      hsnSac: hsn,
      openingQty: qty,
    );

    final parsed = [
      row(2, 'Rice Bag', salePrice: '250', qty: '10'),
      row(3, 'Sugar', salePrice: '40', qty: '5'),
      row(4, ' sugar ', hsn: '1701', qty: '7'),
      row(5, 'Salt', qty: '1'),
    ];

    test('blocks duplicates when not allowed (default)', () {
      final rows = ImportItemsExcelService.buildPreviewRows(
        parsedRows: parsed,
        existingItems: existing,
        units: units,
      );

      expect(rows[0].status, ImportRowStatus.duplicate);
      expect(rows[2].status, ImportRowStatus.duplicate);
      expect(rows.where((r) => r.canImport), hasLength(2));
    });

    test('keeps duplicates importable and flags them when allowed', () {
      final rows = ImportItemsExcelService.buildPreviewRows(
        parsedRows: parsed,
        existingItems: existing,
        units: units,
        allowDuplicateNames: true,
      );

      expect(rows.every((r) => r.canImport), isTrue);
      expect(rows[0].matchingItemId, 'item-1');
      expect(rows[0].issueMessage, contains('existing item'));
      expect(rows[1].hasNameConflict, isFalse);
      expect(rows[2].sameNameAsEarlierRow, isTrue);
      expect(rows[2].issueMessage, contains('another row'));
      expect(rows[3].hasNameConflict, isFalse);
    });

    test('planMerge groups by name, sums qty and targets existing item', () {
      final rows = ImportItemsExcelService.buildPreviewRows(
        parsedRows: parsed,
        existingItems: existing,
        units: units,
        allowDuplicateNames: true,
      );

      final groups = ImportItemsExcelService.planMerge(rows);

      expect(groups, hasLength(3));
      expect(groups[0].existingItemId, 'item-1');
      expect(groups[0].form.openingQty, 10);

      final sugar = groups[1];
      expect(sugar.existingItemId, isNull);
      expect(sugar.rows, hasLength(2));
      expect(sugar.form.openingQty, 12);
      expect(sugar.form.salePrice, 40);
      expect(sugar.form.hsn, '1701');

      expect(groups[2].rows.single.itemName, 'Salt');
    });
  });
}
