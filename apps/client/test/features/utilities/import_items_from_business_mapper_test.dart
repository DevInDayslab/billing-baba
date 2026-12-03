import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/utils/item_tax_rate.dart';
import 'package:billing_baba/features/utilities/application/import_items_from_business_mapper.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:flutter_test/flutter_test.dart';

const _pcs = InventoryUnit(id: 'u-pcs', fullName: 'Pieces', shortName: 'PCS');
const _kg = InventoryUnit(id: 'u-kg', fullName: 'Kilogram', shortName: 'KG');

InventoryItem _item(
  String id,
  String name, {
  ItemType type = ItemType.product,
  double? quantity,
  String? unit,
}) {
  return InventoryItem(
    id: id,
    name: name,
    type: type,
    quantity: quantity,
    salePrice: 120,
    purchasePrice: 80,
    mrp: 150,
    hsnCode: '1006',
    description: 'Basmati',
    defaultTaxRate: 18,
    baseUnitShortName: unit,
  );
}

List<ImportItemPreviewRow> _build(
  List<InventoryItem> items, {
  List<InventoryItem> existing = const [],
  List<InventoryUnit> units = const [_pcs, _kg],
  bool includeStock = false,
}) {
  return buildBusinessItemImportRows(
    source: SourceItemsSnapshot(items: items),
    existingItems: existing,
    units: units,
    includeStock: includeStock,
  );
}

void main() {
  test('copies prices, MRP, HSN, description and tax rate', () {
    final form = _build([_item('a', 'Rice', unit: 'KG')]).single.importForm!;
    expect(form.salePrice, 120);
    expect(form.atPrice, 80);
    expect(form.mrp, 150);
    expect(form.hsn, '1006');
    expect(form.description, 'Basmati');
    expect(form.taxRate, ItemTaxRate.labelForPercent(18));
  });

  test('unit is matched by name in this business', () {
    final form = _build([_item('a', 'Rice', unit: 'KG')]).single.importForm!;
    expect(form.baseUnitId, 'u-kg');
  });

  test('stock off -> opening quantity 0', () {
    final form = _build([
      _item('a', 'Rice', quantity: 12, unit: 'KG'),
    ]).single.importForm!;
    expect(form.openingQty, 0);
  });

  test('stock on -> opening quantity copied', () {
    final form = _build(
      [_item('a', 'Rice', quantity: 12, unit: 'KG')],
      includeStock: true,
    ).single.importForm!;
    expect(form.openingQty, 12);
  });

  test('stock on but negative or missing quantity -> 0', () {
    final rows = _build(
      [
        _item('a', 'Rice', quantity: -3, unit: 'KG'),
        _item('b', 'Wheat', unit: 'KG'),
      ],
      includeStock: true,
    );
    expect(rows[0].importForm!.openingQty, 0);
    expect(rows[1].importForm!.openingQty, 0);
  });

  test('service never gets opening quantity', () {
    final form = _build(
      [_item('a', 'Delivery', type: ItemType.service, quantity: 5)],
      includeStock: true,
    ).single.importForm!;
    expect(form.openingQty, 0);
  });

  test('item already in current business is a non-importable duplicate', () {
    final rows = _build(
      [_item('a', 'rice', unit: 'KG'), _item('b', 'Wheat', unit: 'KG')],
      existing: [_item('x', 'Rice')],
    );
    expect(rows[0].status, ImportRowStatus.duplicate);
    expect(rows[0].canImport, isFalse);
    expect(rows[1].canImport, isTrue);
  });

  test('no units configured -> error row, not a crash', () {
    final rows = _build([_item('a', 'Rice', unit: 'KG')], units: const []);
    expect(rows.single.status, ImportRowStatus.error);
  });

  test('empty source -> no rows', () {
    expect(_build(const []), isEmpty);
  });
}
