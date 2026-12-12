import 'package:billing_baba/features/inventory/utils/gst_tax_rate_catalog.dart';
import 'package:billing_baba/features/inventory/utils/item_tax_rate.dart';
import 'package:billing_baba/features/pos/application/pos_tax_calculator.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/held_bill.dart';
import 'package:billing_baba/features/pos/models/payment_entry.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:flutter/material.dart';

/// Tax option meaning "charge each item its own GST rate".
const posItemWiseTaxOptionValue = 'As per item';

/// Dropdown entry for [posItemWiseTaxOptionValue].
const posItemWiseTaxRateOption = GstTaxRateOption(
  value: posItemWiseTaxOptionValue,
  title: 'As per item',
);

class PosCartState {
  const PosCartState({
    this.items = const [],
    this.customerName,
    this.partyId,
    this.payments = const [],
    this.heldBills = const [],
    this.warehouseLabel = 'Main Store',
    this.priceListLabel = 'Retail Price',
    this.billDiscountPercent = 0,
    this.billDiscountFixedAmount = 0,
    this.taxOption = PosCartState.defaultTaxOption,
    this.orderType = SaleScreenOrderType.pos,
    this.invoiceNumber = 'Auto',
    this.invoiceNumberMode = InvoiceNumberMode.auto,
    this.documentDate,
    this.invoiceTime,
    this.returnSourceDocumentId,
    this.returnQtyBySourceLineId = const {},
    this.returnSourceDocumentsById = const {},
    this.editingDocumentId,
    this.gstEnabled = true,
    this.isInterState = false,
  });

  /// Bill tax option meaning "charge each item its own GST rate".
  static const itemWiseTaxOption = posItemWiseTaxOptionValue;

  /// New bills charge each item its own rate; a [GstTaxRateCatalog] label
  /// chosen by the cashier overrides it for the whole bill.
  static const defaultTaxOption = itemWiseTaxOption;

  final List<CartItem> items;
  final String? customerName;
  final String? partyId;
  final List<PaymentEntry> payments;
  final List<HeldBill> heldBills;
  final String warehouseLabel;
  final String priceListLabel;
  final double billDiscountPercent;

  /// Flat bill discount (₹); used when [billDiscountPercent] is 0.
  final double billDiscountFixedAmount;

  final String taxOption;
  final SaleScreenOrderType orderType;
  final String invoiceNumber;
  final InvoiceNumberMode invoiceNumberMode;
  final DateTime? documentDate;
  final TimeOfDay? invoiceTime;

  /// Original sale document id when [orderType] is sale return.
  final String? returnSourceDocumentId;

  /// Return qty keyed by source invoice line id.
  final Map<String, int> returnQtyBySourceLineId;

  /// Cached original sale documents referenced by [returnQtyBySourceLineId].
  final Map<String, SalesDocumentDto> returnSourceDocumentsById;

  bool get hasReturnSelections =>
      returnQtyBySourceLineId.values.any((q) => q > 0);

  /// When set, checkout updates this document instead of creating a new one.
  final String? editingDocumentId;

  bool get isEditingExistingDocument =>
      editingDocumentId != null && editingDocumentId!.isNotEmpty;

  /// GST is on for this business (and not under composite scheme).
  final bool gstEnabled;

  /// The customer's state differs from the business's state.
  final bool isInterState;

  bool get usesBillDiscountFixed => billDiscountFixedAmount > 0;

  DateTime get effectiveDocumentDate {
    final date = documentDate;
    if (date != null) {
      return DateTime(date.year, date.month, date.day);
    }
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  bool get usesItemWiseTax => taxOption.trim() == itemWiseTaxOption;

  /// Bill-level rate chosen by the cashier, or null for item-wise tax.
  double? get overrideTaxPercent => usesItemWiseTax
      ? null
      : ItemTaxRate.invoiceLinePercent(ItemTaxRate.parsePercent(taxOption));

  /// The bill-level rate, 0 when each item carries its own rate.
  double get billGstPercent => overrideTaxPercent ?? 0;

  PosTaxSettings get taxSettings => PosTaxSettings(
    gstEnabled: gstEnabled,
    isInterState: isInterState,
    overridePercent: overrideTaxPercent,
    forceIgst: taxOption.trim().toUpperCase().startsWith('IGST'),
  );

  PosCartTax get taxBreakdown => computePosCartTax(
    items: items,
    billDiscountAmount: billDiscountAmount,
    settings: taxSettings,
  );

  bool get usesIgst => taxSettings.usesIgst;

  double get subtotal =>
      items.fold(0, (sum, item) => sum + item.lineDiscountBaseGross);

  double get totalDiscount =>
      items.fold(0, (sum, item) => sum + item.lineDiscountSavings);

  double get taxableAmount => subtotal - totalDiscount;

  double get billDiscountAmount {
    if (usesBillDiscountFixed) {
      if (taxableAmount <= 0) return 0;
      return billDiscountFixedAmount.clamp(0, taxableAmount).toDouble();
    }
    return taxableAmount * billDiscountPercent / 100;
  }

  /// Value before tax, after line and bill discounts. Tax-inclusive prices
  /// have their GST taken out.
  double get taxableAfterBillDiscount => taxBreakdown.taxable;

  double get igst => taxBreakdown.igst;

  double get cgst => taxBreakdown.cgst;

  double get sgst => taxBreakdown.sgst;

  double get totalTax => taxBreakdown.totalTax;

  double get roundOff {
    final beforeRound = taxableAfterBillDiscount + totalTax;
    final rounded = beforeRound.roundToDouble();
    return rounded - beforeRound;
  }

  double get totalPayable => taxableAfterBillDiscount + totalTax + roundOff;

  double get totalPaid => payments.fold(0, (sum, entry) => sum + entry.amount);

  double get balance => totalPaid - totalPayable;

  int get totalItems => items.length;

  int get totalQty => items.fold(0, (sum, item) => sum + item.quantity);

  PosCartState copyWith({
    List<CartItem>? items,
    String? customerName,
    bool clearCustomerName = false,
    String? partyId,
    bool clearPartyId = false,
    List<PaymentEntry>? payments,
    List<HeldBill>? heldBills,
    String? warehouseLabel,
    String? priceListLabel,
    double? billDiscountPercent,
    double? billDiscountFixedAmount,
    String? taxOption,
    SaleScreenOrderType? orderType,
    String? invoiceNumber,
    InvoiceNumberMode? invoiceNumberMode,
    DateTime? documentDate,
    bool clearDocumentDate = false,
    TimeOfDay? invoiceTime,
    bool clearInvoiceTime = false,
    String? returnSourceDocumentId,
    bool clearReturnSourceDocumentId = false,
    Map<String, int>? returnQtyBySourceLineId,
    bool clearReturnQtyBySourceLineId = false,
    Map<String, SalesDocumentDto>? returnSourceDocumentsById,
    bool clearReturnSourceDocumentsById = false,
    String? editingDocumentId,
    bool clearEditingDocumentId = false,
    bool? gstEnabled,
    bool? isInterState,
  }) {
    return PosCartState(
      items: items ?? this.items,
      customerName: clearCustomerName
          ? null
          : (customerName ?? this.customerName),
      partyId: clearPartyId ? null : (partyId ?? this.partyId),
      payments: payments ?? this.payments,
      heldBills: heldBills ?? this.heldBills,
      warehouseLabel: warehouseLabel ?? this.warehouseLabel,
      priceListLabel: priceListLabel ?? this.priceListLabel,
      billDiscountPercent: billDiscountPercent ?? this.billDiscountPercent,
      billDiscountFixedAmount:
          billDiscountFixedAmount ?? this.billDiscountFixedAmount,
      taxOption: taxOption ?? this.taxOption,
      orderType: orderType ?? this.orderType,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      invoiceNumberMode: invoiceNumberMode ?? this.invoiceNumberMode,
      documentDate: clearDocumentDate
          ? null
          : (documentDate ?? this.documentDate),
      invoiceTime: clearInvoiceTime ? null : (invoiceTime ?? this.invoiceTime),
      returnSourceDocumentId: clearReturnSourceDocumentId
          ? null
          : (returnSourceDocumentId ?? this.returnSourceDocumentId),
      returnQtyBySourceLineId: clearReturnQtyBySourceLineId
          ? const {}
          : (returnQtyBySourceLineId ?? this.returnQtyBySourceLineId),
      returnSourceDocumentsById: clearReturnSourceDocumentsById
          ? const {}
          : (returnSourceDocumentsById ?? this.returnSourceDocumentsById),
      editingDocumentId: clearEditingDocumentId
          ? null
          : (editingDocumentId ?? this.editingDocumentId),
      gstEnabled: gstEnabled ?? this.gstEnabled,
      isInterState: isInterState ?? this.isInterState,
    );
  }

  PosCartState clearedReturnContext() {
    return copyWith(
      clearReturnSourceDocumentId: true,
      clearReturnQtyBySourceLineId: true,
      clearReturnSourceDocumentsById: true,
      items: const [],
      payments: const [],
    );
  }

  /// Ensures [taxOption] matches a catalog entry when possible.
  String get normalizedTaxOption {
    return GstTaxRateCatalog.findByValue(taxOption)?.value ?? taxOption;
  }
}

/// After editing a split-payment row, fill the next row with the remaining
/// balance and clear any rows after that.
List<PaymentEntry> applySplitPaymentCascade({
  required List<PaymentEntry> payments,
  required int editedIndex,
  required double amount,
  required double totalPayable,
}) {
  if (editedIndex < 0 || editedIndex >= payments.length) return payments;

  final updated = [
    for (final payment in payments) payment.copyWith(),
  ];
  updated[editedIndex] = updated[editedIndex].copyWith(amount: amount);

  if (payments.length <= 1 || editedIndex >= payments.length - 1) {
    return updated;
  }

  final allocated = updated
      .take(editedIndex + 1)
      .fold<double>(0, (sum, payment) => sum + payment.amount);
  final remainder = (totalPayable - allocated).clamp(0.0, double.infinity);
  updated[editedIndex + 1] = updated[editedIndex + 1].copyWith(
    amount: remainder,
  );

  for (var index = editedIndex + 2; index < updated.length; index++) {
    updated[index] = updated[index].copyWith(amount: 0);
  }

  return updated;
}

/// Total of a held bill, taxed item-wise under [settings].
double heldBillTotal(
  List<CartItem> items, {
  PosTaxSettings settings = const PosTaxSettings(),
}) {
  final tax = computePosCartTax(
    items: items,
    billDiscountAmount: 0,
    settings: settings,
  );
  return (tax.taxable + tax.totalTax).roundToDouble();
}
