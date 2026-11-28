import 'package:billing_baba/features/parties/utils/walk_in_party_ids.dart';
import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/pos_constants.dart';
import 'package:billing_baba/features/sale_screen/application/sale_return_party_resolver.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const businessId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

  test('walk-in cart resolves business-scoped party id', () {
    final cart = const PosCartState(
      orderType: SaleScreenOrderType.saleReturn,
    );
    expect(
      returnSourcePartyId(businessId: businessId, cart: cart),
      walkInPartyIdForBusiness(businessId),
    );
  });

  test('walk-in query includes legacy and scoped ids', () {
    final scoped = walkInPartyIdForBusiness(businessId);
    final ids = returnSourcePartyIdsForQuery(
      businessId: businessId,
      primaryPartyId: scoped,
    );
    expect(ids, contains(PosConstants.walkInPartyId));
    expect(ids, contains(scoped));
  });
}
