import 'package:billing_baba/features/sales/application/sales_documents_list_provider.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Document kind selected on the unified sale screen (per cart tab).
enum SaleScreenOrderType {
  pos,
  taxInvoice,
  billOfSupply,
  estimate,
  proforma,
  saleOrder,
  deliveryChallan;

  String get label => switch (this) {
    SaleScreenOrderType.pos => 'POS',
    SaleScreenOrderType.taxInvoice => 'Tax Invoice',
    SaleScreenOrderType.billOfSupply => 'Bill of Supply',
    SaleScreenOrderType.estimate => 'Estimate / Quotation',
    SaleScreenOrderType.proforma => 'Proforma Invoice',
    SaleScreenOrderType.saleOrder => 'Sale Order',
    SaleScreenOrderType.deliveryChallan => 'Delivery Challan',
  };

  IconData get menuIcon => switch (this) {
    SaleScreenOrderType.pos => LucideIcons.scanBarcode,
    SaleScreenOrderType.taxInvoice => LucideIcons.fileText,
    SaleScreenOrderType.billOfSupply => LucideIcons.fileSpreadsheet,
    SaleScreenOrderType.estimate => LucideIcons.fileClock,
    SaleScreenOrderType.proforma => LucideIcons.fileBadge,
    SaleScreenOrderType.saleOrder => LucideIcons.shoppingBag,
    SaleScreenOrderType.deliveryChallan => LucideIcons.truck,
  };

  String get documentNumberLabel => switch (this) {
    SaleScreenOrderType.pos => 'Invoice No.',
    SaleScreenOrderType.taxInvoice => 'Invoice No.',
    SaleScreenOrderType.billOfSupply => 'Invoice No.',
    SaleScreenOrderType.estimate => 'Quotation No.',
    SaleScreenOrderType.proforma => 'Proforma No.',
    SaleScreenOrderType.saleOrder => 'Order No.',
    SaleScreenOrderType.deliveryChallan => 'Challan No.',
  };

  SalesDocumentType get documentType => switch (this) {
    SaleScreenOrderType.pos => SalesDocumentType.pos,
    SaleScreenOrderType.taxInvoice => SalesDocumentType.taxInvoice,
    SaleScreenOrderType.billOfSupply => SalesDocumentType.billOfSupply,
    SaleScreenOrderType.estimate => SalesDocumentType.estimate,
    SaleScreenOrderType.proforma => SalesDocumentType.estimate,
    SaleScreenOrderType.saleOrder => SalesDocumentType.saleOrder,
    SaleScreenOrderType.deliveryChallan => SalesDocumentType.deliveryChallan,
  };

  String get documentSeries => switch (this) {
    SaleScreenOrderType.pos => SalesConstants.posSeries,
    SaleScreenOrderType.taxInvoice => SalesConstants.defaultDocumentSeries,
    SaleScreenOrderType.billOfSupply => SalesConstants.defaultDocumentSeries,
    SaleScreenOrderType.estimate => SalesConstants.estimateSeries,
    SaleScreenOrderType.proforma => SalesConstants.proformaSeries,
    SaleScreenOrderType.saleOrder => SalesConstants.saleOrderSeries,
    SaleScreenOrderType.deliveryChallan => SalesConstants.challanSeries,
  };

  bool get requiresPayment => switch (this) {
    SaleScreenOrderType.pos => true,
    SaleScreenOrderType.taxInvoice => true,
    SaleScreenOrderType.billOfSupply => true,
    _ => false,
  };

  bool get allowsWalkInParty => this == SaleScreenOrderType.pos;

  bool get usesCommandSyncFinalize => requiresPayment;

  String get primaryActionLabel => requiresPayment
      ? 'Pay & Complete (F2)'
      : 'Save & Finalize (F2)';

  String successMessage(String docNumber) => switch (this) {
    SaleScreenOrderType.pos => 'Sale $docNumber completed',
    SaleScreenOrderType.taxInvoice => 'Tax invoice $docNumber saved',
    SaleScreenOrderType.billOfSupply => 'Bill of supply $docNumber saved',
    SaleScreenOrderType.estimate => 'Estimate $docNumber saved',
    SaleScreenOrderType.proforma => 'Proforma $docNumber saved',
    SaleScreenOrderType.saleOrder => 'Sale order $docNumber saved',
    SaleScreenOrderType.deliveryChallan =>
      'Delivery challan $docNumber saved',
  };

  String? get partyRequiredMessage => allowsWalkInParty
      ? null
      : 'Select a customer for $label';

  SalesDocumentListScope? get listScope => switch (this) {
    SaleScreenOrderType.estimate => estimateListScope(),
    SaleScreenOrderType.proforma => proformaListScope(),
    SaleScreenOrderType.saleOrder => saleOrderListScope(),
    SaleScreenOrderType.deliveryChallan => deliveryChallanListScope(),
    SaleScreenOrderType.taxInvoice ||
    SaleScreenOrderType.billOfSupply ||
    SaleScreenOrderType.pos => null,
  };

  static List<SaleScreenOrderType> get dropdownOptions =>
      SaleScreenOrderType.values;

  static SaleScreenOrderType fromStorageKey(String? key) {
    if (key == null || key.isEmpty) return SaleScreenOrderType.pos;
    return SaleScreenOrderType.values.firstWhere(
      (value) => value.name == key,
      orElse: () => SaleScreenOrderType.pos,
    );
  }
}
