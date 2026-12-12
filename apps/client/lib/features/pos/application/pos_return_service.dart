import 'package:billing_baba/features/command_sync/application/command_sync_providers.dart';
import 'package:billing_baba/features/pos/application/pos_sale_mapper.dart';
import 'package:billing_baba/features/pos/models/payment_entry.dart';
import 'package:billing_baba/features/pos/models/pos_sale.dart';
import 'package:billing_baba/features/pos/models/pos_sale_line_item.dart';
import 'package:billing_baba/features/pos/models/return_item.dart';
import 'package:billing_baba/features/pos/pos_constants.dart';
import 'package:billing_baba/features/pos/pos_exceptions.dart';
import 'package:billing_baba/features/sales/data/sales_invoice_command_repository.dart';
import 'package:billing_baba/features/sales/data/sales_return_command_repository.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/models/sales_document_draft_input.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

part 'pos_return_service.g.dart';

const _uuid = Uuid();

@Riverpod(keepAlive: true)
Future<PosReturnService> posReturnService(Ref ref) async {
  final commandRepository = await ref.watch(
    salesReturnCommandRepositoryProvider.future,
  );
  return PosReturnService(commandRepository: commandRepository);
}

class PosReturnService {
  PosReturnService({required SalesReturnCommandRepository commandRepository})
    : _commandRepository = commandRepository;

  final SalesReturnCommandRepository _commandRepository;

  Future<PosSale> processReturn({
    required PosSale originalSale,
    required List<ReturnItem> returnItems,
    required PaymentMode refundMode,
    String? godownId,
  }) async {
    final totalRefundAmount = returnItems.fold<double>(
      0,
      (sum, item) => sum + item.refundTotal,
    );
    return processReturnFromDocument(
      originalDocumentId: originalSale.id,
      originalDocNumber: originalSale.docNumber,
      partyId: originalSale.partyId,
      customerName: originalSale.customerName,
      returnItems: returnItems,
      payments: [
        PaymentEntry(mode: refundMode, amount: totalRefundAmount),
      ],
      isInterState: originalSale.items.any(
        (item) => (item.igstAmount ?? 0) > 0,
      ),
      godownId: godownId,
    );
  }

  Future<PosSale> processReturnFromDocument({
    required String originalDocumentId,
    required String originalDocNumber,
    required String? partyId,
    required String? customerName,
    required List<ReturnItem> returnItems,
    required List<PaymentEntry> payments,
    bool isInterState = false,
    String? godownId,
  }) async {
    if (returnItems.isEmpty) {
      throw const PosRepositoryException(
        message: 'No items selected for return',
      );
    }

    final totalRefundAmount = returnItems.fold<double>(
      0,
      (sum, item) => sum + item.refundTotal,
    );

    // Tax is saved line by line from the original sale's rates.
    final draftInput = SalesDocumentDraftInput(
      documentType: SalesDocumentType.salesReturn,
      documentSeries: SalesConstants.posReturnSeries,
      partyId: partyId ?? PosConstants.walkInPartyId,
      convertedFromId: originalDocumentId,
      documentDate: DateTime.now(),
      godownId: godownId,
      items: buildReturnSaleLines(returnItems),
      taxOption: 'NONE',
      isInterState: isInterState,
      notes: 'Return for $originalDocNumber',
    );

    final itemNameToId = {
      for (final item in returnItems) item.name: item.itemId,
    };

    final draft = await _commandRepository.saveDraft(
      draftInput,
      itemNameToId: itemNameToId,
    );

    final paymentLines = mapPosPaymentsToFinalizeCommands(
      payments: payments,
      totalPayable: totalRefundAmount,
    );

    await _commandRepository.finalize(
      documentId: draft.id,
      localDocumentNumber: draft.documentNumber,
      godownId: godownId,
      payment: paymentLines != null && paymentLines.isNotEmpty
          ? paymentLines.first
          : FinalizeSalePaymentCommand(
              amount: totalRefundAmount.toStringAsFixed(2),
              paymentMode: 'cash',
            ),
    );

    final finalizedDto =
        await _commandRepository.getDocument(draft.id) ?? draft;
    final completedAt =
        DateTime.tryParse(finalizedDto.createdAt) ?? DateTime.now();

    final resolvedPayments = payments.isNotEmpty
        ? payments
        : [PaymentEntry(mode: PaymentMode.cash, amount: totalRefundAmount)];

    return PosSale(
      id: finalizedDto.id,
      docNumber: finalizedDto.documentNumber ?? finalizedDto.id,
      partyId: partyId,
      customerName: customerName,
      items: returnItems
          .map(
            (item) => PosSaleLineItem(
              name: item.name,
              quantity: item.quantity,
              lineTotal: item.lineTotal,
              itemId: item.itemId,
              unit: item.unit,
              unitPrice: double.tryParse(item.unitPrice),
            ),
          )
          .toList(),
      payments: resolvedPayments,
      paymentMethod: _paymentModeToApi(resolvedPayments.first.mode),
      totalAmount: totalRefundAmount,
      taxAmount: double.tryParse(finalizedDto.taxAmount) ?? 0,
      finalAmount: totalRefundAmount,
      completedAt: completedAt,
      itemCount: returnItems.fold<int>(0, (sum, item) => sum + item.quantity),
      notes: 'Return for $originalDocNumber',
    );
  }

  String _paymentModeToApi(PaymentMode mode) => switch (mode) {
    PaymentMode.cash => 'cash',
    PaymentMode.upi => 'upi',
    PaymentMode.card => 'card',
    PaymentMode.bank => 'bank_transfer',
  };
}

/// Return line for [returnQty] units of an original sale [line]: refunds the
/// same share of what was charged, with the tax rate the sale applied.
ReturnItem returnItemFromSaleLine(
  PosSaleLineItem line, {
  required int returnQty,
}) {
  final soldQty = line.quantity;
  final chargedPerUnit = soldQty > 0
      ? line.lineTotal / soldQty
      : (line.unitPrice ?? 0);
  final tax =
      (line.cgstAmount ?? 0) + (line.sgstAmount ?? 0) + (line.igstAmount ?? 0);
  final taxable = line.lineTotal - tax;
  final rate = tax > 0 && taxable > 0 ? tax / taxable * 100 : 0.0;
  return ReturnItem(
    itemId: line.itemId ?? '',
    name: line.name,
    quantity: returnQty,
    unit: line.unit ?? 'pcs',
    unitPrice: (line.unitPrice ?? chargedPerUnit).toStringAsFixed(4),
    lineTotal: chargedPerUnit * returnQty,
    taxPercent: double.parse(rate.toStringAsFixed(2)),
  );
}

/// Sale-return document lines for [returnItems], priced at what was actually
/// charged per unit and taxed at each line's original rate.
List<SaleLineItem> buildReturnSaleLines(List<ReturnItem> returnItems) {
  return [
    for (final item in returnItems)
      SaleLineItem(
        id: _uuid.v4(),
        itemId: item.itemId,
        itemName: item.name,
        qty: item.quantity.toDouble(),
        unit: item.unit,
        pricePerUnit: item.quantity > 0
            ? item.lineTotal / item.quantity
            : (double.tryParse(item.unitPrice) ?? 0),
        discountPercent: 0,
        taxPercent: item.taxPercent,
        priceIsTaxInclusive: item.priceIsTaxInclusive,
        mrp: double.tryParse(item.unitPrice) ?? 0,
      ),
  ];
}
