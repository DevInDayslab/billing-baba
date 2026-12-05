import 'package:billing_baba/features/inventory/utils/item_tax_rate.dart';
import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/models/cart_line_additional_information.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/payment_entry.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_order_type_from_document.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/shared/utils/date_time_utils.dart';
import 'package:flutter/material.dart';

PosCartState hydratePosCartFromSalesDocument({
  required SalesDocumentDto document,
  required Map<String, PosItem> posItemsById,
  String? partyName,
}) {
  final orderType = orderTypeForSalesDocument(document);
  if (orderType == null) {
    throw StateError(
      'This transaction (${document.documentType}) cannot be edited on the '
      'sale screen. Open it from its own section instead.',
    );
  }

  final date = DateTimeUtils.parseApiDateTime(document.documentDate);
  final documentDate = DateTime(date.year, date.month, date.day);
  final invoiceTime = TimeOfDay.fromDateTime(date);

  final assignedNumber = document.documentNumber?.trim() ?? '';
  final invoiceNumber = assignedNumber.isNotEmpty ? assignedNumber : 'Auto';
  final invoiceNumberMode = assignedNumber.isNotEmpty
      ? InvoiceNumberMode.manual
      : InvoiceNumberMode.auto;

  final items = <CartItem>[];
  for (final line in document.lines) {
    final qty = (double.tryParse(line.quantity) ?? 0).round();
    if (qty <= 0) continue;

    final unitPrice = double.tryParse(line.unitPrice) ?? 0;
    final discountAmount = double.tryParse(line.discountAmount) ?? 0;
    final lineSubtotal = qty * unitPrice;
    final discountPercent = lineSubtotal > 0
        ? (discountAmount / lineSubtotal) * 100
        : 0.0;

    final catalogItem = posItemsById[line.itemId];
    final posItem =
        catalogItem ??
        PosItem(
          id: line.itemId,
          name: line.itemId,
          sku: line.itemId,
          price: unitPrice,
          stock: 0,
          unit: line.unit.trim().isEmpty ? 'pcs' : line.unit,
        );

    final unitPriceOverride = (unitPrice - posItem.price).abs() > 0.0001
        ? unitPrice
        : null;

    items.add(
      CartItem(
        item: posItem,
        quantity: qty,
        discountPercent: discountPercent.clamp(0, 100).toDouble(),
        unitPriceOverride: unitPriceOverride,
        serverLineId: line.id,
        allowInsufficientStock: true,
        additionalInformationFields: cartLineAdditionalFieldsFromSerialNo(
          line.serialNo,
        ),
      ),
    );
  }

  final taxOption = _resolveBillTaxOption(document.lines);
  final payments = _resolvePayments(document, orderType);

  return PosCartState(
    items: items,
    customerName: partyName,
    partyId: document.partyId,
    payments: payments,
    taxOption: taxOption,
    orderType: orderType,
    invoiceNumber: invoiceNumber,
    invoiceNumberMode: invoiceNumberMode,
    documentDate: documentDate,
    invoiceTime: invoiceTime,
    editingDocumentId: document.id,
    returnSourceDocumentId: orderType == SaleScreenOrderType.saleReturn
        ? document.convertedFromId
        : null,
  );
}

String _resolveBillTaxOption(List<SalesDocumentLineDto> lines) {
  if (lines.isEmpty) return PosCartState.defaultTaxOption;

  SalesDocumentLineDto? firstWithTax;
  for (final line in lines) {
    if ((double.tryParse(line.taxRate) ?? 0) > 0) {
      firstWithTax = line;
      break;
    }
  }
  if (firstWithTax == null) return 'None';

  final igst = double.tryParse(firstWithTax.igstAmount) ?? 0;
  if (igst > 0) {
    final rate = double.tryParse(firstWithTax.taxRate) ?? 0;
    return ItemTaxRate.labelForPercent(rate).startsWith('IGST')
        ? ItemTaxRate.labelForPercent(rate)
        : 'IGST @ ${rate.toStringAsFixed(0)}%';
  }

  final rate = double.tryParse(firstWithTax.taxRate) ?? 0;
  final label = ItemTaxRate.labelForPercent(rate);
  if (label != 'None') return label;
  return PosCartState.defaultTaxOption;
}

List<PaymentEntry> _resolvePayments(
  SalesDocumentDto document,
  SaleScreenOrderType orderType,
) {
  if (!orderType.requiresPayment) return const [];

  final total = double.tryParse(document.totalAmount) ?? 0;
  final paid = double.tryParse(document.paidAmount) ?? 0;
  if (paid <= 0 && total <= 0) return const [];

  if (paid <= 0) return const [];

  final mode = _paymentModeFromApi(document.paymentMode);
  return [PaymentEntry(mode: mode, amount: paid)];
}

PaymentMode _paymentModeFromApi(String? apiValue) {
  return switch (apiValue) {
    'upi' => PaymentMode.upi,
    'card' => PaymentMode.card,
    'bank_transfer' => PaymentMode.bank,
    _ => PaymentMode.cash,
  };
}
