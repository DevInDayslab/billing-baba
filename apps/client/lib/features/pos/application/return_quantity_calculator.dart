import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';

/// Computes how much can still be returned against an original sale line.
class ReturnQuantityCalculator {
  const ReturnQuantityCalculator._();

  static int soldQuantity(SalesDocumentLineDto line) {
    return (double.tryParse(line.quantity) ?? 0).floor();
  }

  static int returnedQuantityForItem({
    required String itemId,
    required List<SalesDocumentDto> priorReturns,
  }) {
    var total = 0;
    for (final document in priorReturns) {
      for (final line in document.lines) {
        if (line.itemId != itemId) continue;
        total += (double.tryParse(line.quantity) ?? 0).floor();
      }
    }
    return total;
  }

  static int maxReturnableQuantity({
    required SalesDocumentLineDto sourceLine,
    required List<SalesDocumentDto> priorReturns,
  }) {
    final sold = soldQuantity(sourceLine);
    if (sold <= 0) return 0;
    final alreadyReturned = returnedQuantityForItem(
      itemId: sourceLine.itemId,
      priorReturns: priorReturns,
    );
    return (sold - alreadyReturned).clamp(0, sold);
  }
}
