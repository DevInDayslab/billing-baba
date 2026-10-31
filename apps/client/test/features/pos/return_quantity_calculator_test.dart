import 'package:billing_baba/features/pos/application/return_quantity_calculator.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sourceLine = SalesDocumentLineDto(
    id: 'line-1',
    itemId: 'item-1',
    quantity: '5',
    unit: 'pcs',
    unitPrice: '100',
    discountAmount: '0',
    taxType: 'gst',
    taxRate: '18',
    cgstAmount: '0',
    sgstAmount: '0',
    igstAmount: '0',
    lineTotal: '500',
    sortOrder: 0,
  );

  test('max returnable subtracts prior returns for same item', () {
    final prior = [
      SalesDocumentDto(
        id: 'ret-1',
        documentType: 'sales_return',
        status: 'finalized',
        documentSeries: 'POS-RET',
        isGstFormal: false,
        subtotal: '200',
        discountTotal: '0',
        taxAmount: '0',
        totalAmount: '200',
        documentDate: '2026-01-01T00:00:00.000Z',
        createdAt: '2026-01-01T00:00:00.000Z',
        updatedAt: '2026-01-01T00:00:00.000Z',
        convertedFromId: 'sale-1',
        lines: const [
          SalesDocumentLineDto(
            id: 'ret-line-1',
            itemId: 'item-1',
            quantity: '2',
            unit: 'pcs',
            unitPrice: '100',
            discountAmount: '0',
            taxType: 'gst',
            taxRate: '18',
            cgstAmount: '0',
            sgstAmount: '0',
            igstAmount: '0',
            lineTotal: '200',
            sortOrder: 0,
          ),
        ],
      ),
    ];

    expect(
      ReturnQuantityCalculator.maxReturnableQuantity(
        sourceLine: sourceLine,
        priorReturns: prior,
      ),
      3,
    );
  });
}
