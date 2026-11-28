import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/sale_screen/application/sale_edit_route_redirect.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_order_type_from_document.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('saleScreenLocationForDocumentEdit', () {
    test('builds sale-screen deep link', () {
      expect(
        saleScreenLocationForDocumentEdit('doc-9'),
        '${AppRoutes.saleScreen}?documentId=doc-9',
      );
    });
  });

  group('orderTypeForSalesDocument', () {
    test('maps proforma by series', () {
      const doc = SalesDocumentDto(
        id: 'p1',
        documentType: 'estimate',
        status: 'finalized',
        documentSeries: SalesConstants.proformaSeries,
        isGstFormal: true,
        subtotal: '0',
        discountTotal: '0',
        taxAmount: '0',
        totalAmount: '0',
        documentDate: '2026-10-13T00:00:00Z',
        createdAt: '2026-10-13T00:00:00Z',
        updatedAt: '2026-10-13T00:00:00Z',
      );
      expect(orderTypeForSalesDocument(doc), SaleScreenOrderType.proforma);
    });

    test('maps tax invoice', () {
      const doc = SalesDocumentDto(
        id: 's1',
        documentType: 'tax_invoice',
        status: 'finalized',
        documentSeries: SalesConstants.defaultDocumentSeries,
        isGstFormal: true,
        subtotal: '0',
        discountTotal: '0',
        taxAmount: '0',
        totalAmount: '0',
        documentDate: '2026-10-13T00:00:00Z',
        createdAt: '2026-10-13T00:00:00Z',
        updatedAt: '2026-10-13T00:00:00Z',
      );
      expect(orderTypeForSalesDocument(doc), SaleScreenOrderType.taxInvoice);
    });
  });
}
