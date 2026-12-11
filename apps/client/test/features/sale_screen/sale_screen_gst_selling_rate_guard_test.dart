import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_gst_selling_rate_guard.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const posItem = PosItem(
    id: 'item-1',
    name: 'Widget',
    sku: 'W1',
    price: 100,
    stock: 5,
  );

  final inventoryItem = InventoryItem(
    id: 'item-1',
    name: 'Widget',
    type: ItemType.product,
    purchasePriceTaxInclusive: false,
    salePriceTaxInclusive: false,
  );

  group('SaleScreenGstSellingRateGuard', () {
    test('flags ex-tax purchase on GST tax invoice', () {
      final cart = PosCartState(
        orderType: SaleScreenOrderType.taxInvoice,
        taxOption: 'GST @ 18%',
        items: [CartItem(item: posItem, quantity: 1)],
      );

      final lines =
          SaleScreenGstSellingRateGuard.cartLinesMissingGstSellingRate(
            cart: cart,
            inventoryItems: [inventoryItem],
          );

      expect(lines, hasLength(1));
    });

    test('skips when GST selling rate is already set', () {
      final cart = PosCartState(
        orderType: SaleScreenOrderType.taxInvoice,
        taxOption: 'GST @ 18%',
        items: [CartItem(item: posItem, quantity: 1)],
      );

      final lines =
          SaleScreenGstSellingRateGuard.cartLinesMissingGstSellingRate(
            cart: cart,
            inventoryItems: [
              inventoryItem.copyWith(gstInclusiveSalePrice: 118),
            ],
          );

      expect(lines, isEmpty);
    });

    test('item-wise tax on a tax invoice is a GST bill', () {
      final cart = PosCartState(
        orderType: SaleScreenOrderType.taxInvoice,
        taxOption: PosCartState.itemWiseTaxOption,
        items: [CartItem(item: posItem, quantity: 1)],
      );

      expect(SaleScreenGstSellingRateGuard.isGstBill(cart), isTrue);
    });

    test('nothing is a GST bill when GST is switched off', () {
      final cart = PosCartState(
        orderType: SaleScreenOrderType.taxInvoice,
        taxOption: 'GST @ 18%',
        gstEnabled: false,
        items: [CartItem(item: posItem, quantity: 1)],
      );

      expect(SaleScreenGstSellingRateGuard.isGstBill(cart), isFalse);
    });

    test('skips non-GST bills', () {
      final cart = PosCartState(
        orderType: SaleScreenOrderType.billOfSupply,
        taxOption: 'NONE',
        items: [CartItem(item: posItem, quantity: 1)],
      );

      final lines =
          SaleScreenGstSellingRateGuard.cartLinesMissingGstSellingRate(
            cart: cart,
            inventoryItems: [inventoryItem],
          );

      expect(lines, isEmpty);
    });
  });
}
