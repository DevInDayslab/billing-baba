import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/shared/utils/date_time_utils.dart';

/// One line on a return-source invoice card.
class ReturnSourceInvoiceLinePreview {
  const ReturnSourceInvoiceLinePreview({
    required this.sourceLineId,
    required this.itemId,
    required this.name,
    required this.quantity,
    required this.unitPrice,
  });

  final String sourceLineId;
  final String itemId;
  final String name;
  final double quantity;
  final double unitPrice;
}

/// Summary row for the POS sale-return invoice browser.
class ReturnSourceInvoice {
  const ReturnSourceInvoice({
    required this.id,
    required this.documentNumber,
    required this.documentDate,
    required this.documentType,
    required this.typeLabel,
    required this.lines,
    required this.totalLineCount,
  });

  factory ReturnSourceInvoice.fromDto(
    SalesDocumentDto dto, {
    required Map<String, String> itemNamesById,
    List<SalesDocumentLineDto>? linesForDisplay,
  }) {
    final sourceLines = linesForDisplay ?? dto.lines;
    final lines = sourceLines
        .map(
          (line) => ReturnSourceInvoiceLinePreview(
            sourceLineId: line.id,
            itemId: line.itemId,
            name: itemNamesById[line.itemId]?.trim().isNotEmpty == true
                ? itemNamesById[line.itemId]!.trim()
                : line.itemId,
            quantity: double.tryParse(line.quantity) ?? 0,
            unitPrice: double.tryParse(line.unitPrice) ?? 0,
          ),
        )
        .toList();

    return ReturnSourceInvoice(
      id: dto.id,
      documentNumber: dto.documentNumber ?? dto.id,
      documentDate: DateTimeUtils.parseApiDateTime(dto.documentDate),
      documentType: dto.documentType,
      typeLabel: _typeLabel(dto.documentType),
      lines: lines,
      totalLineCount: lines.length,
    );
  }

  final String id;
  final String documentNumber;
  final DateTime documentDate;
  final String documentType;
  final String typeLabel;
  final List<ReturnSourceInvoiceLinePreview> lines;
  final int totalLineCount;

  static String _typeLabel(String type) => switch (type) {
    'pos' => 'POS',
    'tax_invoice' => 'Tax Invoice',
    'bill_of_supply' => 'Bill of Supply',
    _ => type,
  };
}
