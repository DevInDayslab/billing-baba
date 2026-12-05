import 'package:billing_baba/features/pos/models/payment_entry.dart';
import 'package:billing_baba/features/pos/models/pos_sale.dart';
import 'package:billing_baba/features/pos/models/pos_sale_line_item.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/shared/utils/date_time_utils.dart';

PosSale posSaleFromSalesDocument(
  SalesDocumentDto dto, {
  String? customerName,
}) {
  final completedAt = DateTimeUtils.parseApiDateTime(dto.documentDate);
  final lineItems = <PosSaleLineItem>[];
  for (final line in dto.lines) {
    final serial = line.serialNo?.trim();
    lineItems.add(
      PosSaleLineItem(
        name: line.itemId,
        quantity: (double.tryParse(line.quantity) ?? 0).floor(),
        lineTotal: double.tryParse(line.lineTotal) ?? 0,
        itemId: line.itemId,
        unit: line.unit,
        unitPrice: double.tryParse(line.unitPrice),
        additionalInformation: serial != null && serial.isNotEmpty
            ? serial
            : null,
        cgstAmount: double.tryParse(line.cgstAmount),
        sgstAmount: double.tryParse(line.sgstAmount),
        igstAmount: double.tryParse(line.igstAmount),
      ),
    );
  }

  return PosSale(
    id: dto.id,
    docNumber: dto.documentNumber ?? dto.id,
    partyId: dto.partyId,
    customerName: customerName,
    completedAt: completedAt,
    totalAmount: double.tryParse(dto.subtotal) ?? 0,
    taxAmount: double.tryParse(dto.taxAmount) ?? 0,
    finalAmount: double.tryParse(dto.totalAmount) ?? 0,
    itemCount: lineItems.fold<int>(0, (sum, line) => sum + line.quantity),
    paymentMethod: dto.paymentMode,
    payments: [
      PaymentEntry(
        mode: PaymentMode.cash,
        amount: double.tryParse(dto.totalAmount) ?? 0,
      ),
    ],
    items: lineItems,
    notes: dto.notes,
  );
}

PosSale posSaleFromSalesDocumentWithNames(
  SalesDocumentDto dto, {
  required Map<String, String> itemNamesById,
  String? customerName,
}) {
  final base = posSaleFromSalesDocument(dto, customerName: customerName);
  return PosSale(
    id: base.id,
    docNumber: base.docNumber,
    partyId: base.partyId,
    customerName: customerName ?? base.customerName,
    completedAt: base.completedAt,
    totalAmount: base.totalAmount,
    taxAmount: base.taxAmount,
    finalAmount: base.finalAmount,
    itemCount: base.itemCount,
    paymentMethod: base.paymentMethod,
    payments: base.payments,
    notes: base.notes,
    items: [
      for (final item in base.items)
        PosSaleLineItem(
          name: itemNamesById[item.itemId ?? ''] ?? item.name,
          quantity: item.quantity,
          lineTotal: item.lineTotal,
          itemId: item.itemId,
          unit: item.unit,
          unitPrice: item.unitPrice,
          additionalInformation: item.additionalInformation,
          cgstAmount: item.cgstAmount,
          sgstAmount: item.sgstAmount,
          igstAmount: item.igstAmount,
        ),
    ],
  );
}
