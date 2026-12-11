import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/application/pos_tax_calculator.dart';
import 'package:collection/collection.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';

List<CartItem> buildReturnCartItems({
  required Map<String, SalesDocumentDto> sourceDocumentsById,
  required Map<String, int> qtyBySourceLineId,
  required Map<String, PosItem> itemsById,
}) {
  final cartItems = <CartItem>[];
  for (final entry in qtyBySourceLineId.entries) {
    final sourceLineId = entry.key;
    final qty = entry.value;
    if (qty <= 0) continue;

    SalesDocumentLineDto? matchedLine;
    String? documentId;
    for (final document in sourceDocumentsById.values) {
      matchedLine = document.lines
          .where((line) => line.id == sourceLineId)
          .firstOrNull;
      if (matchedLine != null) {
        documentId = document.id;
        break;
      }
    }
    if (matchedLine == null || documentId == null) continue;

    final line = matchedLine;
    final item = itemsById[line.itemId];
    if (item == null) continue;
    final unitPrice = double.tryParse(line.unitPrice) ?? item.price;
    final soldQty = (double.tryParse(line.quantity) ?? 0).floor();
    final discountAmount = double.tryParse(line.discountAmount) ?? 0;
    final gross = unitPrice * soldQty;
    final discountPercent = gross > 0
        ? (discountAmount / gross * 100).clamp(0, 100).toDouble()
        : 0;

    cartItems.add(
      CartItem(
        item: item,
        quantity: qty,
        discountPercent: discountPercent.toDouble(),
        unitPriceOverride: unitPrice,
        allowInsufficientStock: true,
        returnSourceLineId: sourceLineId,
        returnSourceDocumentId: documentId,
        lineTaxPercent: double.tryParse(line.taxRate) ?? 0,
        lineTaxInclusive: inferSavedLineTaxInclusive(line),
      ),
    );
  }
  return cartItems;
}

Map<String, SalesDocumentDto> pruneReturnSourceDocuments({
  required Map<String, SalesDocumentDto> sourceDocumentsById,
  required Map<String, int> qtyBySourceLineId,
}) {
  final activeDocumentIds = <String>{};
  for (final document in sourceDocumentsById.values) {
    for (final line in document.lines) {
      if ((qtyBySourceLineId[line.id] ?? 0) > 0) {
        activeDocumentIds.add(document.id);
      }
    }
  }
  return {
    for (final entry in sourceDocumentsById.entries)
      if (activeDocumentIds.contains(entry.key)) entry.key: entry.value,
  };
}

/// Return lines carry the original invoice's own rates, so the return cart
/// charges them item-wise. IGST follows the original invoice.
String inferReturnTaxOption(SalesDocumentDto sourceDocument) =>
    PosCartState.itemWiseTaxOption;

/// Whether the original invoice charged IGST.
bool sourceDocumentUsesIgst(SalesDocumentDto sourceDocument) =>
    sourceDocument.lines.any(
      (line) => (double.tryParse(line.igstAmount) ?? 0) > 0,
    );

PosItem posItemFromInventoryFallback({
  required SalesDocumentLineDto line,
  required PosItem? inventoryItem,
}) {
  if (inventoryItem != null) return inventoryItem;
  return PosItem(
    id: line.itemId,
    name: line.itemId,
    sku: line.itemId,
    price: double.tryParse(line.unitPrice) ?? 0,
    stock: 0,
    unit: line.unit,
  );
}
