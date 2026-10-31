import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Maps classic "add" routes to the sale-screen document dropdown value.
SaleScreenOrderType? orderTypeForCreatePath(String matchedLocation) {
  return switch (matchedLocation) {
    AppRoutes.addSale => SaleScreenOrderType.taxInvoice,
    AppRoutes.addEstimate => SaleScreenOrderType.estimate,
    AppRoutes.addProforma => SaleScreenOrderType.proforma,
    AppRoutes.addSaleOrder => SaleScreenOrderType.saleOrder,
    AppRoutes.addDeliveryChallan => SaleScreenOrderType.deliveryChallan,
    AppRoutes.addCreditNote => SaleScreenOrderType.saleReturn,
    _ => null,
  };
}

/// True when desktop should use the sale screen for sale-side create and edit.
bool desktopSaleScreenTransactionUiEnabled(Ref ref) {
  if (!AppPlatform.current.isDesktop) return false;
  return ref.read(saleTransactionCreateUiProvider) ==
      SaleTransactionCreateUi.saleScreen;
}

/// When sale-screen create mode is on (desktop), redirect add routes to `/sale-screen`.
String? redirectCreatePathToSaleScreen(Ref ref, GoRouterState state) {
  if (!desktopSaleScreenTransactionUiEnabled(ref)) return null;

  final orderType = orderTypeForCreatePath(state.matchedLocation);
  if (orderType == null) return null;

  final query = <String, String>{'orderType': orderType.name};

  final partyId = state.uri.queryParameters['partyId'];
  if (partyId != null && partyId.isNotEmpty) {
    query['partyId'] = partyId;
  }
  final partyName = state.uri.queryParameters['partyName'];
  if (partyName != null && partyName.isNotEmpty) {
    query['partyName'] = partyName;
  }

  return Uri(
    path: AppRoutes.saleScreen,
    queryParameters: query,
  ).toString();
}

/// Builds a sale-screen URL for programmatic navigation (quick create, etc.).
String saleScreenLocationForOrderType(
  SaleScreenOrderType orderType, {
  String? partyId,
  String? partyName,
}) {
  final query = <String, String>{'orderType': orderType.name};
  if (partyId != null && partyId.isNotEmpty) {
    query['partyId'] = partyId;
  }
  if (partyName != null && partyName.isNotEmpty) {
    query['partyName'] = partyName;
  }
  return Uri(path: AppRoutes.saleScreen, queryParameters: query).toString();
}
