import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';

/// Maps a persisted sales document to the sale-screen document dropdown value.
SaleScreenOrderType? orderTypeForSalesDocument(SalesDocumentDto document) {
  final type = SalesDocumentType.fromApiValue(document.documentType);
  return switch (type) {
    SalesDocumentType.pos => SaleScreenOrderType.pos,
    SalesDocumentType.billOfSupply => SaleScreenOrderType.billOfSupply,
    SalesDocumentType.saleOrder => SaleScreenOrderType.saleOrder,
    SalesDocumentType.deliveryChallan => SaleScreenOrderType.deliveryChallan,
    SalesDocumentType.salesReturn => SaleScreenOrderType.saleReturn,
    SalesDocumentType.estimate when document.documentSeries ==
            SalesConstants.proformaSeries =>
      SaleScreenOrderType.proforma,
    SalesDocumentType.estimate => SaleScreenOrderType.estimate,
    SalesDocumentType.taxInvoice ||
    SalesDocumentType.normalInvoice =>
      SaleScreenOrderType.taxInvoice,
    null => null,
  };
}
