import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/sale_screen/application/sale_create_route_redirect.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Path parameter key for each desktop sale-side edit route.
String? documentIdFromEditRoute(GoRouterState state) {
  final params = state.pathParameters;
  return params['invoiceId'] ??
      params['estimateId'] ??
      params['proformaId'] ??
      params['orderId'] ??
      params['challanId'] ??
      params['creditNoteId'];
}

bool _isSaleScreenEditRoute(String matchedLocation) {
  return matchedLocation.startsWith('${AppRoutes.editSale}/') ||
      matchedLocation.startsWith('${AppRoutes.editEstimate}/') ||
      matchedLocation.startsWith('${AppRoutes.editProforma}/') ||
      matchedLocation.startsWith('${AppRoutes.editSaleOrder}/') ||
      matchedLocation.startsWith('${AppRoutes.editDeliveryChallan}/') ||
      matchedLocation.startsWith('${AppRoutes.editCreditNote}/');
}

/// When sale-screen mode is selected (desktop), redirect edit routes to `/sale-screen`.
String? redirectEditPathToSaleScreen(Ref ref, GoRouterState state) {
  if (!desktopSaleScreenTransactionUiEnabled(ref)) return null;
  if (!_isSaleScreenEditRoute(state.matchedLocation)) return null;

  final documentId = documentIdFromEditRoute(state);
  if (documentId == null || documentId.isEmpty) return null;

  return Uri(
    path: AppRoutes.saleScreen,
    queryParameters: {'documentId': documentId},
  ).toString();
}

String saleScreenLocationForDocumentEdit(String documentId) {
  return Uri(
    path: AppRoutes.saleScreen,
    queryParameters: {'documentId': documentId},
  ).toString();
}
