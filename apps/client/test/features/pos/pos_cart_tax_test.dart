import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/application/pos_sale_mapper.dart';
import 'package:billing_baba/features/pos/application/pos_tax_calculator.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:flutter_test/flutter_test.dart';

// The "GST TEST" item from the bug report: ₹118 including 18% GST.
final _gstTest = CartItem(
  item: const PosItem(
    id: 'gst-test',
    name: 'GST TEST',
    sku: 'gst-test',
    price: 118,
    stock: 10,
    taxPercent: 18,
    priceIsTaxInclusive: true,
  ),
  quantity: 1,
);

void main() {
  group('isPosSaleInterState', () {
    final parties = [
      PartyModel(id: 'p-mh', name: 'Pune Co', phone: '9000000001', state: 'Maharashtra'),
      PartyModel(id: 'p-mp', name: 'Indore Co', phone: '9000000002', state: 'Madhya Pradesh'),
      PartyModel(id: 'p-none', name: 'No State', phone: '9000000003'),
    ];

    test('customer in another state is inter-state', () {
      expect(
        isPosSaleInterState(
          businessState: 'Madhya Pradesh',
          partyId: 'p-mh',
          parties: parties,
        ),
        isTrue,
      );
    });

    test('same state, walk-in, unknown or state-less customer is intra-state', () {
      for (final id in [null, 'p-mp', 'p-none', 'missing']) {
        expect(
          isPosSaleInterState(
            businessState: 'Madhya Pradesh',
            partyId: id,
            parties: parties,
          ),
          isFalse,
          reason: 'party $id',
        );
      }
    });
  });

  group('PosCartState tax', () {
    test('new carts charge each item its own rate', () {
      expect(const PosCartState().taxOption, PosCartState.itemWiseTaxOption);
    });

    test('a tax-inclusive ₹118 item totals ₹118, not ₹139', () {
      final cart = PosCartState(items: [_gstTest]);
      expect(cart.totalTax, closeTo(18, 0.001));
      expect(cart.cgst, closeTo(9, 0.001));
      expect(cart.sgst, closeTo(9, 0.001));
      expect(cart.totalPayable, 118);
    });

    test('no tax when GST is off', () {
      final cart = PosCartState(items: [_gstTest], gstEnabled: false);
      expect(cart.totalTax, 0);
      expect(cart.totalPayable, 118);
    });

    test('customer in another state gets IGST', () {
      final cart = PosCartState(items: [_gstTest], isInterState: true);
      expect(cart.usesIgst, isTrue);
      expect(cart.igst, closeTo(18, 0.001));
      expect(cart.cgst, 0);
    });

    test('choosing a bill rate overrides item rates', () {
      final cart = PosCartState(items: [_gstTest], taxOption: 'GST @ 5%');
      // 118 inclusive of 5% → 112.38 taxable + 5.62 tax.
      expect(cart.totalTax, closeTo(118 - 118 / 1.05, 0.001));
      expect(cart.totalPayable, 118);
    });

    test('choosing None charges no tax', () {
      final cart = PosCartState(items: [_gstTest], taxOption: 'None');
      expect(cart.totalTax, 0);
    });
  });

  group('mapPosCartToDraftInput', () {
    test('saves the line rate, inclusive flag and inter-state supply', () {
      final input = mapPosCartToDraftInput(
        cart: PosCartState(items: [_gstTest], isInterState: true),
      );
      final line = input.items.single;
      expect(line.taxPercent, 18);
      expect(line.priceIsTaxInclusive, isTrue);
      expect(input.taxOption, 'NONE');
      expect(input.isInterState, isTrue);
    });

    test('saves no tax when GST is off', () {
      final input = mapPosCartToDraftInput(
        cart: PosCartState(items: [_gstTest], gstEnabled: false),
      );
      expect(input.items.single.taxPercent, 0);
    });
  });

  test('held bill total uses item rates, not a flat 18%', () {
    expect(heldBillTotal([_gstTest]), 118);
  });
}
