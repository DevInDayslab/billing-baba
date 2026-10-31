import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/features/sale_screen/application/sale_create_route_redirect.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('orderTypeForCreatePath', () {
    test('maps add sale routes to tax invoice', () {
      expect(
        orderTypeForCreatePath(AppRoutes.addSale),
        SaleScreenOrderType.taxInvoice,
      );
    });

    test('maps estimate, proforma, order, challan, and return routes', () {
      expect(
        orderTypeForCreatePath(AppRoutes.addEstimate),
        SaleScreenOrderType.estimate,
      );
      expect(
        orderTypeForCreatePath(AppRoutes.addProforma),
        SaleScreenOrderType.proforma,
      );
      expect(
        orderTypeForCreatePath(AppRoutes.addSaleOrder),
        SaleScreenOrderType.saleOrder,
      );
      expect(
        orderTypeForCreatePath(AppRoutes.addDeliveryChallan),
        SaleScreenOrderType.deliveryChallan,
      );
      expect(
        orderTypeForCreatePath(AppRoutes.addCreditNote),
        SaleScreenOrderType.saleReturn,
      );
    });

    test('returns null for unrelated paths', () {
      expect(orderTypeForCreatePath(AppRoutes.addSaleFa), isNull);
      expect(orderTypeForCreatePath(AppRoutes.saleScreen), isNull);
    });
  });

  group('saleScreenLocationForOrderType', () {
    test('builds query string with order type and party', () {
      final location = saleScreenLocationForOrderType(
        SaleScreenOrderType.estimate,
        partyId: 'p1',
        partyName: 'Acme',
      );
      expect(
        location,
        '${AppRoutes.saleScreen}?orderType=estimate&partyId=p1&partyName=Acme',
      );
    });
  });
}
