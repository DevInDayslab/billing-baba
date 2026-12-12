import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';

abstract final class SaleScreenGstSellingRateGuard {
  static bool isGstBill(PosCartState cart) {
    if (!cart.gstEnabled) return false;
    if (!cart.usesItemWiseTax && cart.billGstPercent <= 0) return false;
    return cart.orderType == SaleScreenOrderType.taxInvoice ||
        cart.orderType == SaleScreenOrderType.pos;
  }

  static bool itemNeedsGstSellingRate(InventoryItem item) {
    if (item.purchasePriceTaxInclusive != false) return false;
    if (item.salePriceTaxInclusive == true) return false;

    final gstRate = item.gstInclusiveSalePrice;
    if (gstRate != null && gstRate > 0) return false;

    return true;
  }

  static List<CartItem> cartLinesMissingGstSellingRate({
    required PosCartState cart,
    required List<InventoryItem> inventoryItems,
  }) {
    if (!isGstBill(cart)) return const [];

    final byId = {for (final item in inventoryItems) item.id: item};
    return cart.items.where((line) {
      final master = byId[line.item.id];
      return master != null && itemNeedsGstSellingRate(master);
    }).toList();
  }
}
