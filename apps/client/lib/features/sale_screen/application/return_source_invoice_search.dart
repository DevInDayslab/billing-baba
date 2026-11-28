import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/shared/utils/date_time_utils.dart';
import 'package:intl/intl.dart';

final _returnSourceSearchDateFormat = DateFormat('dd MMM yyyy');
final _returnSourceSearchMoneyFormat = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

String _amountSearchTokens(String raw) {
  final value = double.tryParse(raw);
  if (value == null) return raw;
  final tokens = <String>[raw, value.toString()]
    ..add(_returnSourceSearchMoneyFormat.format(value))
    ..add(value.toStringAsFixed(2));
  if (value == value.roundToDouble()) {
    tokens.add(value.toInt().toString());
  }
  return tokens.join(' ');
}

bool returnSourceInvoiceMatchesSearch(
  SalesDocumentDto doc, {
  required String query,
  required Map<String, String> itemNamesById,
  required Map<String, String> itemBarcodesById,
}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  if (returnSourceDocumentHeaderMatchesSearch(doc, query: query)) {
    return true;
  }
  return doc.lines.any(
    (line) => returnSourceLineMatchesSearch(
      line,
      query: query,
      itemNamesById: itemNamesById,
      itemBarcodesById: itemBarcodesById,
    ),
  );
}

bool returnSourceDocumentHeaderMatchesSearch(
  SalesDocumentDto doc, {
  required String query,
}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return false;
  return returnSourceDocumentHeaderSearchHaystack(doc).contains(q);
}

bool returnSourceLineMatchesSearch(
  SalesDocumentLineDto line, {
  required String query,
  required Map<String, String> itemNamesById,
  required Map<String, String> itemBarcodesById,
}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return returnSourceLineSearchHaystack(
    line,
    itemNamesById: itemNamesById,
    itemBarcodesById: itemBarcodesById,
  ).contains(q);
}

String returnSourceDocumentHeaderSearchHaystack(SalesDocumentDto doc) {
  final docDate = DateTimeUtils.parseApiDateTime(doc.documentDate);
  final parts = <String>[
    doc.documentNumber ?? '',
    doc.id,
    doc.documentType,
    _returnSourceSearchDateFormat.format(docDate),
    _amountSearchTokens(doc.subtotal),
    _amountSearchTokens(doc.discountTotal),
    _amountSearchTokens(doc.taxAmount),
    _amountSearchTokens(doc.totalAmount),
    _amountSearchTokens(doc.paidAmount),
    if (doc.notes != null) doc.notes!,
  ];

  return parts.join(' ').toLowerCase();
}

String returnSourceLineSearchHaystack(
  SalesDocumentLineDto line, {
  required Map<String, String> itemNamesById,
  required Map<String, String> itemBarcodesById,
}) {
  final name = itemNamesById[line.itemId]?.trim();
  final barcode = itemBarcodesById[line.itemId]?.trim();
  final parts = <String>[
    line.itemId,
    if (name != null && name.isNotEmpty) name,
    if (barcode != null && barcode.isNotEmpty) barcode,
    line.quantity,
    line.unit,
    _amountSearchTokens(line.unitPrice),
    _amountSearchTokens(line.lineTotal),
    if (line.serialNo != null) line.serialNo!,
    if (line.batchNo != null) line.batchNo!,
  ];

  return parts.join(' ').toLowerCase();
}

/// Lines to show on a return-source card when [query] is active.
List<SalesDocumentLineDto> returnSourceInvoiceLinesForDisplay(
  SalesDocumentDto doc, {
  required String query,
  required Map<String, String> itemNamesById,
  required Map<String, String> itemBarcodesById,
}) {
  final trimmed = query.trim();
  if (trimmed.isEmpty) return doc.lines;

  if (returnSourceDocumentHeaderMatchesSearch(doc, query: query)) {
    return doc.lines;
  }

  return doc.lines
      .where(
        (line) => returnSourceLineMatchesSearch(
          line,
          query: query,
          itemNamesById: itemNamesById,
          itemBarcodesById: itemBarcodesById,
        ),
      )
      .toList();
}
