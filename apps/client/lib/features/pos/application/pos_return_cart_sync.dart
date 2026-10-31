import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';

List<CartItem> buildReturnCartItems({
  required SalesDocumentDto sourceDocument,
  required Map<String, int> qtyBySourceLineId,
  required Map<String, PosItem> itemsById,
}) {
  final cartItems = <CartItem>[];
  for (final line in sourceDocument.lines) {
    final qty = qtyBySourceLineId[line.id] ?? 0;
    if (qty <= 0) continue;
    final item = itemsById[line.itemId];
    if (item == null) continue;
    final unitPrice = double.tryParse(line.unitPrice) ?? item.price;
    final soldQty = (double.tryParse(line.quantity) ?? 0).floor();
    final discountAmount = double.tryParse(line.discountAmount) ?? 0;
    final gross = unitPrice * soldQty;
    final discountPercent =
        gross > 0 ? (discountAmount / gross * 100).clamp(0, 100).toDouble() : 0;

    cartItems.add(
      CartItem(
        item: item,
        quantity: qty,
        discountPercent: discountPercent.toDouble(),
        unitPriceOverride: unitPrice,
        allowInsufficientStock: true,
      ),
    );
  }
  return cartItems;
}

String inferReturnTaxOption(SalesDocumentDto sourceDocument) {
  for (final line in sourceDocument.lines) {
    final rate = double.tryParse(line.taxRate) ?? 0;
    if (rate <= 0) continue;
    if (line.taxType.toLowerCase().contains('igst')) {
      return 'IGST @ ${rate.toStringAsFixed(0)}%';
    }
    final label = taxLabelForPercent(rate);
    if (label != 'NONE') return label;
  }
  return PosCartState.defaultTaxOption;
}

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
