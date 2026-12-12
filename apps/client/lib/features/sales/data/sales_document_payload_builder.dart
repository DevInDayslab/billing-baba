import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/utils/sale_bill_tax.dart';
import 'package:billing_baba/features/sales/utils/sale_line_item_tax.dart';
import 'package:billing_baba/features/sales/utils/sale_line_tracking_codec.dart';
import 'package:billing_baba/shared/documents/document_line_id.dart';
import 'package:billing_baba/shared/tax/gst_supply.dart';
import 'package:billing_baba/shared/utils/date_time_utils.dart';
import 'package:flutter/material.dart';

String money(double value) => value.toStringAsFixed(2);

Map<String, dynamic> buildSalesDocumentRowPayload({
  required String documentType,
  required String documentSeries,
  required bool isGstFormal,
  required String documentDate,
  required String subtotal,
  required String discountTotal,
  required String taxAmount,
  required String totalAmount,
  String? partyId,
  String? documentNumber,
  String? convertedFromId,
  String? notes,
  String? posSessionId,
  String? tcsSectionId,
  String? tcsRate,
  String? tcsBaseAmount,
  String? tcsAmount,
}) {
  return {
    'document_type': documentType,
    'status': 'draft',
    'document_series': documentSeries,
    // Always sent, so removing a party or note also syncs.
    'party_id': partyId,
    'is_gst_formal': isGstFormal,
    'document_number': ?documentNumber,
    'document_date': documentDate,
    'converted_from_id': ?convertedFromId,
    'notes': notes,
    'pos_session_id': ?posSessionId,
    'subtotal': subtotal,
    'discount_total': discountTotal,
    'tax_amount': taxAmount,
    'total_amount': totalAmount,
    if (tcsSectionId != null) 'tcs_section_id': tcsSectionId,
    if (tcsRate != null) 'tcs_rate': tcsRate,
    if (tcsBaseAmount != null) 'tcs_base_amount': tcsBaseAmount,
    if (tcsAmount != null) 'tcs_amount': tcsAmount,
  };
}

Map<String, dynamic> buildSalesLineRowPayload({
  required String salesDocumentId,
  required String itemId,
  required SaleLineItem item,
  required int sortOrder,
  required String taxOption,
  SaleLineTaxOptions lineTaxOptions = SaleLineTaxOptions.standard,
  bool isInterState = false,
}) {
  final taxPercent = effectiveSaleLineTaxPercent(
    taxOption: taxOption,
    lineTaxPercent: item.taxPercent,
  );
  final gst = splitLineGst(
    lineTax: saleLineTax(item, options: lineTaxOptions),
    taxPercent: taxPercent,
    interState: isInterState,
  );

  return {
    'sales_document_id': salesDocumentId,
    'item_id': itemId,
    'quantity': money(item.qty),
    'unit': item.unit,
    'unit_price': money(item.pricePerUnit),
    if (item.mrp > 0) 'market_price': money(item.mrp),
    'discount_amount': money(
      item.qty * item.pricePerUnit * item.discountPercent / 100,
    ),
    'tax_type': gst.taxType,
    'tax_rate': money(taxPercent),
    'cgst_amount': money(gst.cgst),
    'sgst_amount': money(gst.sgst),
    'igst_amount': money(gst.igst),
    'line_total': money(saleLineAmount(item, options: lineTaxOptions)),
    'sort_order': sortOrder,
    ...SaleLineTrackingCodec.toPayload(item),
  };
}

({String subtotal, String discountTotal, String taxAmount, String totalAmount})
computeSalesTotals({
  required List<SaleLineItem> items,
  required String taxOption,
  SaleLineTaxOptions lineTaxOptions = SaleLineTaxOptions.standard,
}) {
  final subtotalValue = items.fold<double>(
    0,
    (sum, item) => sum + saleLineSubtotal(item, options: lineTaxOptions),
  );
  final taxValue = resolveSaleTotalTax(
    taxOption: taxOption,
    subtotal: subtotalValue,
    items: items,
    lineTaxOptions: lineTaxOptions,
  );
  final totalValue = resolveSaleRawGrandTotal(
    taxOption: taxOption,
    subtotal: subtotalValue,
    items: items,
    lineTaxOptions: lineTaxOptions,
  );
  return (
    subtotal: money(subtotalValue),
    discountTotal: '0',
    taxAmount: money(taxValue),
    totalAmount: money(totalValue),
  );
}

String apiDocumentDateFromInput({
  DateTime? documentDate,
  TimeOfDay? documentTime,
}) {
  final date = documentDate ?? DateTime.now();
  final time = documentTime ?? TimeOfDay.fromDateTime(date);
  final combined = DateTime(
    date.year,
    date.month,
    date.day,
    time.hour,
    time.minute,
  );
  return DateTimeUtils.toApiIso(combined);
}

String newLineId() => newDocumentLineId();
