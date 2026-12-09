import 'package:billing_baba/features/inventory/models/dto/item_dto.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';

/// A document line enriched with optional inventory item details.
class PrintableLineItem {
  const PrintableLineItem({
    required this.line,
    this.item,
  });

  final SalesDocumentLineDto line;
  final ItemDetailDto? item;

  String get itemId => line.itemId;
  String get displayName => item?.name ?? line.itemId;
  String? get hsnCode => item?.hsnCode;

  /// Second line under the item name: the line's serial, batch, expiry…
  /// when set, else the item's own description.
  String? get description => details ?? item?.description;

  /// "Serial: A1 · Batch: B7 · Exp: 2027-03" (same order and labels as the
  /// server PDFs and WhatsApp), or null when none is set.
  String? get details {
    final parts = <String>[
      for (final (label, value) in [
        ('Serial', line.serialNo),
        ('Batch', line.batchNo),
        ('Model', line.modelNo),
        ('Mfg', line.mfgDate),
        ('Exp', line.expDate),
        ('Size', line.size),
      ])
        if (value != null && value.trim().isNotEmpty) '$label: ${value.trim()}',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}
