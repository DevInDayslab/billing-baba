import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/application/pos_sale_mapper.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/held_bill.dart';
import 'package:billing_baba/features/pos/models/held_bill_storage.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sampleCart = PosCartState(
    items: [
      CartItem(
        item: PosItem(
          id: 'item-1',
          name: 'Tea',
          sku: 'TEA',
          price: 100,
          stock: 5,
        ),
        quantity: 1,
      ),
    ],
  );

  test('maps POS cart to POS draft input', () {
    final input = mapPosCartToDraftInput(
      cart: sampleCart.copyWith(orderType: SaleScreenOrderType.pos),
      posSessionId: 'session-1',
    );
    expect(input.documentType, SalesDocumentType.pos);
    expect(input.documentSeries, SalesConstants.posSeries);
    expect(input.posSessionId, 'session-1');
  });

  test('maps tax invoice order type', () {
    final input = mapPosCartToDraftInput(
      cart: sampleCart.copyWith(orderType: SaleScreenOrderType.taxInvoice),
      posSessionId: 'session-1',
    );
    expect(input.documentType, SalesDocumentType.taxInvoice);
    expect(input.documentSeries, SalesConstants.defaultDocumentSeries);
    expect(input.posSessionId, isNull);
  });

  test('maps proforma to estimate type with PI series', () {
    final input = mapPosCartToDraftInput(
      cart: sampleCart.copyWith(orderType: SaleScreenOrderType.proforma),
    );
    expect(input.documentType, SalesDocumentType.estimate);
    expect(input.documentSeries, SalesConstants.proformaSeries);
  });

  test('maps sale return type to sales_return with POS-RET series', () {
    final input = mapPosCartToDraftInput(
      cart: sampleCart.copyWith(orderType: SaleScreenOrderType.saleReturn),
    );
    expect(input.documentType, SalesDocumentType.salesReturn);
    expect(input.documentSeries, SalesConstants.posReturnSeries);
  });

  test('held bill meta round-trip', () {
    final bill = HeldBill(
      id: 'h1',
      items: sampleCart.items,
      heldAt: DateTime(2026),
      orderType: SaleScreenOrderType.saleOrder,
      partyId: 'party-1',
    );
    final encoded = encodeHeldBillNotes(bill);
    final decoded = decodeHeldBillMeta(
      bill: HeldBill(
        id: bill.id,
        items: bill.items,
        heldAt: bill.heldAt,
        notes: encoded,
      ),
      storedNotes: encoded,
    );
    expect(decoded.orderType, SaleScreenOrderType.saleOrder);
    expect(decoded.partyId, 'party-1');
  });
}
