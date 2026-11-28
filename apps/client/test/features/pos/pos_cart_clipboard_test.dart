import 'package:billing_baba/features/pos/application/pos_cart_clipboard.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:flutter_test/flutter_test.dart';

PosItem _item(String id, {int stock = 10}) => PosItem(
  id: id,
  name: id,
  sku: id,
  price: 100,
  stock: stock,
);

void main() {
  test('mergePastedCartLines adds new lines and merges quantities', () {
    final existing = CartItem(
      item: PosItem(id: 'a', name: 'a', sku: 'a', price: 1, stock: 10),
      quantity: 1,
    );
    final pasted = [
      CartItem(
        item: PosItem(id: 'a', name: 'a', sku: 'a', price: 1, stock: 10),
        quantity: 2,
      ),
      CartItem(
        item: PosItem(id: 'b', name: 'b', sku: 'b', price: 1, stock: 5),
        quantity: 1,
      ),
    ];

    final merged = mergePastedCartLines(
      current: [existing],
      pasted: pasted,
      resolveLive: (item) => item,
      canAddQuantity: (_, qty, {required allowInsufficientStock}) =>
          allowInsufficientStock || qty <= 10,
    );

    expect(merged.result.pastedLineCount, 2);
    expect(merged.result.skippedLineCount, 0);
    expect(merged.items.length, 2);
    expect(merged.items.first.quantity, 3);
    expect(merged.items.last.item.id, 'b');
  });

  test('mergePastedCartLines skips lines over stock', () {
    final merged = mergePastedCartLines(
      current: [],
      pasted: [
        CartItem(item: _item('x', stock: 2), quantity: 5),
      ],
      resolveLive: (item) => item,
      canAddQuantity: (item, qty, {required allowInsufficientStock}) =>
          allowInsufficientStock || qty <= item.stock,
    );

    expect(merged.result.pastedLineCount, 0);
    expect(merged.result.skippedLineCount, 1);
    expect(merged.items, isEmpty);
  });
}
