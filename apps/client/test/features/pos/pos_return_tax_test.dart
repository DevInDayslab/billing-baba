import 'package:billing_baba/features/pos/application/pos_return_cart_sync.dart';
import 'package:billing_baba/features/pos/application/pos_return_service.dart';
import 'package:billing_baba/features/pos/application/pos_tax_calculator.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:billing_baba/features/pos/models/pos_sale_line_item.dart';
import 'package:billing_baba/features/pos/models/return_item.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:flutter_test/flutter_test.dart';

SalesDocumentLineDto _savedLine({
  required String taxRate,
  required String lineTotal,
  String unitPrice = '118',
  String igst = '0',
  String cgst = '0',
}) {
  return SalesDocumentLineDto(
    id: 'line-1',
    itemId: 'item-1',
    quantity: '1',
    unit: 'pcs',
    unitPrice: unitPrice,
    discountAmount: '0',
    taxType: igst != '0' ? 'igst' : 'cgst_sgst',
    taxRate: taxRate,
    cgstAmount: cgst,
    sgstAmount: cgst,
    igstAmount: igst,
    lineTotal: lineTotal,
    sortOrder: 0,
  );
}

const _item = PosItem(
  id: 'item-1',
  name: 'GST TEST',
  sku: 'item-1',
  price: 118,
  stock: 5,
  taxPercent: 5, // master rate changed since the sale
  priceIsTaxInclusive: false,
);

void main() {
  group('saved line tax', () {
    test('a saved line rate wins over the item master rate', () {
      final line = CartItem(
        item: _item,
        quantity: 1,
        lineTaxPercent: 18,
        lineTaxInclusive: true,
      );
      final tax = computePosCartTax(
        items: [line],
        billDiscountAmount: 0,
        settings: const PosTaxSettings(),
      );
      expect(tax.totalTax, closeTo(18, 0.001));
      expect(tax.taxable + tax.totalTax, closeTo(118, 0.001));
    });

    test('line total equal to price × qty means the price included tax', () {
      expect(
        inferSavedLineTaxInclusive(_savedLine(taxRate: '18', lineTotal: '118')),
        isTrue,
      );
    });

    test('line total above price × qty means tax was added on top', () {
      expect(
        inferSavedLineTaxInclusive(
          _savedLine(taxRate: '18', unitPrice: '100', lineTotal: '118'),
        ),
        isFalse,
      );
    });
  });

  test('return cart lines keep the original invoice rate', () {
    final items = buildReturnCartItems(
      sourceDocumentsById: {
        'doc-1': SalesDocumentDto.fromJson({
          'id': 'doc-1',
          'document_type': 'pos',
          'status': 'final',
          'document_series': 'POS',
          'document_date': '2026-12-11T10:00:00Z',
          'subtotal': '100',
          'discount_total': '0',
          'tax_amount': '18',
          'total_amount': '118',
          'created_at': '2026-12-11T10:00:00Z',
          'updated_at': '2026-12-11T10:00:00Z',
          'lines': [
            {
              'id': 'line-1',
              'item_id': 'item-1',
              'quantity': '1',
              'unit': 'pcs',
              'unit_price': '118',
              'discount_amount': '0',
              'tax_type': 'cgst_sgst',
              'tax_rate': '18',
              'cgst_amount': '9',
              'sgst_amount': '9',
              'igst_amount': '0',
              'line_total': '118',
              'sort_order': 0,
            },
          ],
        }),
      },
      qtyBySourceLineId: {'line-1': 1},
      itemsById: {'item-1': _item},
    );
    expect(items.single.lineTaxPercent, 18);
    expect(items.single.lineTaxInclusive, isTrue);
  });

  group('returnItemFromSaleLine', () {
    test('refunds a share of what was charged, tax included', () {
      final item = returnItemFromSaleLine(
        const PosSaleLineItem(
          name: 'GST TEST',
          quantity: 2,
          lineTotal: 236,
          itemId: 'item-1',
          unit: 'pcs',
          unitPrice: 100,
          cgstAmount: 18,
          sgstAmount: 18,
          igstAmount: 0,
        ),
        returnQty: 1,
      );
      expect(item.taxPercent, closeTo(18, 0.01));
      expect(item.priceIsTaxInclusive, isTrue);
      expect(item.refundTotal, closeTo(118, 0.001));
    });

    test('untaxed lines refund the charged amount', () {
      final item = returnItemFromSaleLine(
        const PosSaleLineItem(
          name: 'Pencil',
          quantity: 4,
          lineTotal: 24,
          itemId: 'p',
          unit: 'pcs',
        ),
        returnQty: 2,
      );
      expect(item.taxPercent, 0);
      expect(item.refundTotal, closeTo(12, 0.001));
    });
  });

  group('return draft lines', () {
    test('carry each line rate and inclusive flag', () {
      final lines = buildReturnSaleLines(const [
        ReturnItem(
          itemId: 'item-1',
          name: 'GST TEST',
          quantity: 1,
          unit: 'pcs',
          unitPrice: '118',
          lineTotal: 118,
          taxPercent: 18,
          priceIsTaxInclusive: true,
        ),
      ]);
      expect(lines.single.taxPercent, 18);
      expect(lines.single.priceIsTaxInclusive, isTrue);
      expect(lines.single.pricePerUnit, 118);
    });

    test('refund total adds tax only for tax-exclusive prices', () {
      const exclusive = ReturnItem(
        itemId: 'a',
        name: 'a',
        quantity: 1,
        unit: 'pcs',
        unitPrice: '100',
        lineTotal: 100,
        taxPercent: 18,
        priceIsTaxInclusive: false,
      );
      const inclusive = ReturnItem(
        itemId: 'b',
        name: 'b',
        quantity: 1,
        unit: 'pcs',
        unitPrice: '118',
        lineTotal: 118,
        taxPercent: 18,
        priceIsTaxInclusive: true,
      );
      expect(exclusive.refundTotal, closeTo(118, 0.001));
      expect(inclusive.refundTotal, closeTo(118, 0.001));
    });
  });
}
