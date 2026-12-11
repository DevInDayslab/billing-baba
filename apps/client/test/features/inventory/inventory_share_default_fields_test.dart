import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_detail_header.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_share_details_dialog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only name, MRP, discount and sale price are ticked by default', () {
    final offered = inventoryShareFieldsFor(
      InventoryDetailHeaderMode.product,
      hasImage: false,
    );

    expect(inventoryShareDefaultFields(offered), {
      InventoryShareField.name,
      InventoryShareField.mrp,
      InventoryShareField.discount,
      InventoryShareField.salePrice,
    });
  });

  test('a product photo stays ticked so the one-image card still works', () {
    final offered = inventoryShareFieldsFor(
      InventoryDetailHeaderMode.product,
      hasImage: true,
    );

    expect(
      inventoryShareDefaultFields(offered),
      contains(InventoryShareField.image),
    );
    expect(
      inventoryShareDefaultFields(offered),
      isNot(contains(InventoryShareField.purchasePrice)),
    );
  });
}
