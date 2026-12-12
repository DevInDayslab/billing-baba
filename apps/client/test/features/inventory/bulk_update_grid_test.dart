import 'package:billing_baba/features/inventory/models/bulk_item_row_draft.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_columns.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _item = InventoryItem(
  id: 'i1',
  name: 'Paracetamol',
  type: ItemType.product,
  salePrice: 90,
);

List<String> _keys(
  BulkUpdateItemsTab tab, {
  ItemType type = ItemType.product,
  ItemSettings? settings,
}) => [
  for (final column in bulkUpdateColumns(
    tab,
    BulkUpdateLookups(
      settings: settings ?? ItemSettings.defaults(),
      itemType: type,
    ),
  ))
    column.key,
];

void main() {
  test('settings that are off remove their columns', () {
    final off = ItemSettings.defaults().copyWith(
      wholesalePrice: false,
      hsnSacCode: false,
      itemUnits: false,
    );

    expect(
      _keys(BulkUpdateItemsTab.pricing),
      containsAll(['wholesalePrice', 'hsnCode']),
    );
    expect(
      _keys(BulkUpdateItemsTab.pricing, settings: off),
      isNot(contains('wholesalePrice')),
    );
    expect(
      _keys(BulkUpdateItemsTab.itemInformation, settings: off),
      isNot(anyOf(contains('unit'), contains('hsnCode'))),
    );
  });

  test('services omit purchase price and product-only information', () {
    expect(
      _keys(BulkUpdateItemsTab.pricing, type: ItemType.service),
      isNot(contains('purchasePrice')),
    );
    expect(
      _keys(BulkUpdateItemsTab.itemInformation, type: ItemType.service),
      isNot(anyOf(contains('description'), contains('unit'))),
    );
    expect(_keys(BulkUpdateItemsTab.stock, type: ItemType.service), isEmpty);
  });

  testWidgets('item name stays put while other columns scroll', (tester) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BulkUpdateGrid(
            columns: bulkUpdateColumns(
              BulkUpdateItemsTab.pricing,
              BulkUpdateLookups(
                settings: ItemSettings.defaults(),
                itemType: ItemType.product,
              ),
            ),
            items: const [_item],
            drafts: {'i1': BulkItemRowDraft.fromItem(_item)},
            selectedIds: const {},
            allSelected: false,
            rowKeyOf: (id) => id,
            columnFilters: const {},
            onColumnFilterChanged: (_, _) {},
            onToggleAll: () {},
            onToggleItem: (_) {},
            onDraftChanged: (_) {},
          ),
        ),
      ),
    );
    final name = find.text('ITEM NAME *');
    final category = find.text('CATEGORY');
    final nameX = tester.getTopLeft(name).dx;
    final categoryX = tester.getTopLeft(category).dx;

    await tester.drag(category, const Offset(-200, 0));
    await tester.pump();

    expect(tester.getTopLeft(name).dx, nameX);
    expect(tester.getTopLeft(category).dx, lessThan(categoryX));
    expect(tester.takeException(), isNull);
  });

  testWidgets('pinned names scroll up and down with their rows', (
    tester,
  ) async {
    final items = [
      for (var i = 0; i < 40; i++)
        InventoryItem(id: 'i$i', name: 'Item $i', type: ItemType.product),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BulkUpdateGrid(
            columns: bulkUpdateColumns(
              BulkUpdateItemsTab.stock,
              BulkUpdateLookups(
                settings: ItemSettings.defaults(),
                itemType: ItemType.product,
              ),
            ),
            items: items,
            drafts: {
              for (final item in items)
                item.id: BulkItemRowDraft.fromItem(item),
            },
            selectedIds: const {},
            allSelected: false,
            rowKeyOf: (id) => id,
            columnFilters: const {},
            onColumnFilterChanged: (_, _) {},
            onToggleAll: () {},
            onToggleItem: (_) {},
            onDraftChanged: (_) {},
          ),
        ),
      ),
    );
    final lists = tester
        .widgetList<ListView>(find.byType(ListView))
        .map((list) => list.controller!)
        .toList();

    lists.last.jumpTo(300);
    await tester.pump();
    expect(lists.first.offset, 300);

    lists.first.jumpTo(100);
    await tester.pump();
    expect(lists.last.offset, 100);
    expect(tester.takeException(), isNull);
  });
}
