import 'package:billing_baba/features/documents/application/document_number_preview.dart';
import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/models/cart_line_additional_information.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/payment_entry.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sales/data/sales_invoice_command_repository.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/models/sales_document_draft_input.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();
String _posTaxOptionForCart(PosCartState cart) {
  final option = cart.taxOption;
  if (option == 'None' || option == 'Exempt') return 'NONE';
  if (cart.billGstPercent <= 0) return 'NONE';
  if (cart.usesIgst) return option;
  final saleLabel = taxLabelForPercent(cart.billGstPercent);
  return saleLabel == 'NONE' ? option : saleLabel;
}

/// Maps POS cart state into command-sync sales draft input.
SalesDocumentDraftInput mapPosCartToDraftInput({
  required PosCartState cart,
  String? posSessionId,
  String? partyId,
  String? notes,
  SaleScreenOrderType? orderType,
  bool useSystemDocumentDateTime = false,
  bool calculateTaxBasedOnMrp = false,
}) {
  final resolvedType = orderType ?? cart.orderType;
  final now = DateTime.now();
  final documentDate = useSystemDocumentDateTime
      ? DateTime(now.year, now.month, now.day)
      : cart.effectiveDocumentDate;
  final documentTime = useSystemDocumentDateTime
      ? TimeOfDay.fromDateTime(now)
      : cart.invoiceTime;
  return SalesDocumentDraftInput(
    documentId: cart.editingDocumentId,
    documentType: resolvedType.documentType,
    documentSeries: resolvedType.documentSeries,
    partyId: partyId ?? cart.partyId,
    documentDate: documentDate,
    documentTime: documentTime,
    notes: notes,
    requestedDocumentNumber: requestedPosDocumentNumber(cart),
    items: mapPosCartItemsToSaleLines(
      cart.items,
      billDiscountAmount: cart.billDiscountAmount,
    ),
    taxOption: _posTaxOptionForCart(cart),
    posSessionId: resolvedType == SaleScreenOrderType.pos ? posSessionId : null,
    calculateTaxBasedOnMrp: calculateTaxBasedOnMrp,
  );
}

String? requestedPosDocumentNumber(PosCartState cart) {
  if (cart.invoiceNumberMode != InvoiceNumberMode.manual) return null;
  final number = cart.invoiceNumber.trim();
  if (number.isEmpty || isUnsetDocumentNumber(number)) return null;
  return number;
}

List<SaleLineItem> mapPosCartItemsToSaleLines(
  List<CartItem> items, {
  required double billDiscountAmount,
}) {
  final taxableBeforeBill = items.fold<double>(
    0,
    (sum, item) => sum + item.lineTotal,
  );

  return [
    for (final cartItem in items)
      _mapCartItemToSaleLine(
        cartItem,
        billDiscountShare: taxableBeforeBill > 0
            ? cartItem.lineTotal / taxableBeforeBill * billDiscountAmount
            : 0,
      ),
  ];
}

SaleLineItem _mapCartItemToSaleLine(
  CartItem cartItem, {
  required double billDiscountShare,
}) {
  final gross = cartItem.lineDiscountBaseGross;
  final lineDiscount = cartItem.lineDiscountSavings;
  final totalDiscount = lineDiscount + billDiscountShare;
  final discountPercent = gross > 0 ? totalDiscount / gross * 100 : 0.0;

  return SaleLineItem(
    id: _uuid.v4(),
    serverLineId: cartItem.serverLineId,
    itemId: cartItem.item.id,
    itemName: cartItem.item.name,
    qty: cartItem.quantity.toDouble(),
    unit: cartItem.item.unit,
    pricePerUnit: cartItem.lineDiscountBaseUnitPrice,
    discountPercent: discountPercent,
    mrp: cartItem.item.mrp ?? 0,
    serialNo: cartLineAdditionalInformationForSerialNo(
      cartItem.additionalInformationFields,
    ),
  );
}

List<FinalizeSalePaymentCommand>? mapPosPaymentsToFinalizeCommands({
  required List<PaymentEntry> payments,
  required double totalPayable,
  bool defaultFullPaymentWhenEmpty = true,
}) {
  if (totalPayable <= 0) return null;

  final resolved = payments.isNotEmpty
      ? payments
      : (defaultFullPaymentWhenEmpty
            ? [PaymentEntry(mode: PaymentMode.cash, amount: totalPayable)]
            : const <PaymentEntry>[]);
  if (resolved.isEmpty) return null;

  if (resolved.length == 1) {
    final entry = resolved.first;
    return [
      FinalizeSalePaymentCommand(
        amount: entry.amount.toStringAsFixed(4),
        paymentMode: _paymentModeToApi(entry.mode),
        bankAccountId: entry.bankAccountId,
      ),
    ];
  }

  return resolved
      .where((e) => e.amount > 0)
      .map(
        (e) => FinalizeSalePaymentCommand(
          amount: e.amount.toStringAsFixed(4),
          paymentMode: _paymentModeToApi(e.mode),
          bankAccountId: e.bankAccountId,
        ),
      )
      .toList();
}

@Deprecated('Use mapPosPaymentsToFinalizeCommands')
FinalizeSalePaymentCommand? mapPosPaymentsToFinalizeCommand({
  required List<PaymentEntry> payments,
  required double totalPayable,
}) {
  final lines = mapPosPaymentsToFinalizeCommands(
    payments: payments,
    totalPayable: totalPayable,
  );
  return lines?.firstOrNull;
}

extension _FirstOrNull<E> on List<E> {
  E? get firstOrNull => isEmpty ? null : first;
}

String _paymentModeToApi(PaymentMode mode) => switch (mode) {
  PaymentMode.cash => 'cash',
  PaymentMode.upi => 'upi',
  PaymentMode.card => 'card',
  PaymentMode.bank => 'bank_transfer',
};
