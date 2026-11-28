import 'package:billing_baba/features/parties/utils/walk_in_party_ids.dart';
import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/pos_constants.dart';

/// Party id used to load return-source invoices for the current cart selection.
String? returnSourcePartyId({
  required String businessId,
  required PosCartState cart,
}) {
  final cartPartyId = cart.partyId?.trim();
  if (cartPartyId != null && cartPartyId.isNotEmpty) {
    if (isWalkInPartyId(businessId, cartPartyId)) {
      return walkInPartyIdForBusiness(businessId);
    }
    return cartPartyId;
  }
  if (isWalkInCartCustomerName(cart.customerName)) {
    return walkInPartyIdForBusiness(businessId);
  }
  return null;
}

/// All party ids that may appear on historical walk-in sale documents.
List<String> returnSourcePartyIdsForQuery({
  required String businessId,
  required String primaryPartyId,
}) {
  if (isWalkInPartyId(businessId, primaryPartyId)) {
    return {
      primaryPartyId,
      walkInPartyIdForBusiness(businessId),
      PosConstants.walkInPartyId,
    }.toList();
  }
  return [primaryPartyId];
}

bool isWalkInReturnSourceParty({
  required String businessId,
  required String partyId,
}) {
  return isWalkInPartyId(businessId, partyId);
}

/// Party id stored on the return document at checkout.
String resolveReturnCheckoutPartyId({
  required String businessId,
  required PosCartState cart,
  String? sourceDocumentPartyId,
}) {
  final fromCart = returnSourcePartyId(businessId: businessId, cart: cart);
  if (fromCart != null && fromCart.isNotEmpty) return fromCart;
  final fromSource = sourceDocumentPartyId?.trim();
  if (fromSource != null && fromSource.isNotEmpty) return fromSource;
  return walkInPartyIdForBusiness(businessId);
}
