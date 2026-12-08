import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/purchases/data/purchase_document_payload_builder.dart';
import 'package:billing_baba/features/purchases/models/dto/purchase_document_dto.dart';
import 'package:billing_baba/features/purchases/models/purchase_bill_form_model.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/utils/sale_line_tracking_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('purchase line row payload', () {
    test('carries batch, expiry and mfg when set', () {
      final payload = buildPurchaseLineRowPayload(
        purchaseDocumentId: 'p1',
        itemId: 'i1',
        sortOrder: 0,
        item: PurchaseLineItem(
          id: 'l1',
          qty: 5,
          pricePerUnit: 2,
          batchNo: ' B-1 ',
          expDate: DateTime(2027, 3, 31),
          mfgDate: DateTime(2026, 3, 1),
        ),
      );
      expect(payload['batch_no'], 'B-1');
      expect(payload['exp_date'], '2027-03-31');
      expect(payload['mfg_date'], '2026-03-01');
    });

    test('omits the keys when nothing is entered', () {
      final payload = buildPurchaseLineRowPayload(
        purchaseDocumentId: 'p1',
        itemId: 'i1',
        sortOrder: 0,
        item: const PurchaseLineItem(id: 'l1', qty: 1, pricePerUnit: 1),
      );
      expect(payload.containsKey('batch_no'), isFalse);
      expect(payload.containsKey('exp_date'), isFalse);
      expect(payload.containsKey('mfg_date'), isFalse);
    });

    test('copyWith can set and clear expiry', () {
      final line = const PurchaseLineItem(id: 'l1').copyWith(
        expDate: DateTime(2027, 1, 1),
      );
      expect(line.expDate, DateTime(2027, 1, 1));
      expect(line.copyWith(clearExpDate: true).expDate, isNull);
    });
  });

  group('sale line batch allocations', () {
    final alloc = [
      BatchAllocation(batchNo: 'A', qty: 2, expDate: DateTime(2027, 1, 31)),
      const BatchAllocation(batchNo: 'B', qty: 1),
    ];

    test('payload and local storage carry the allocation json', () {
      final item = SaleLineItem(id: 'l1', batchAllocations: alloc);
      final payload = SaleLineTrackingCodec.toPayload(item);
      expect(payload['batch_allocations'], isA<String>());
      expect(
        SaleLineTrackingCodec.localStorageFields(item).batchAllocations,
        payload['batch_allocations'],
      );
    });

    test('no allocation means no key', () {
      final payload = SaleLineTrackingCodec.toPayload(
        const SaleLineItem(id: 'l1'),
      );
      expect(payload.containsKey('batch_allocations'), isFalse);
    });

    test('applyFromLineDto restores the allocation list', () {
      final json = BatchAllocation.listToJson(alloc);
      final dto = SalesDocumentLineDto(
        id: 'l1',
        itemId: 'i1',
        quantity: '3',
        unit: 'pcs',
        unitPrice: '1',
        discountAmount: '0',
        taxType: 'none',
        taxRate: '0',
        cgstAmount: '0',
        sgstAmount: '0',
        igstAmount: '0',
        lineTotal: '3',
        sortOrder: 0,
        batchAllocations: json,
      );
      final line = SaleLineTrackingCodec.applyFromLineDto(
        const SaleLineItem(id: 'l1'),
        dto,
      );
      expect(line.batchAllocations.map((a) => a.batchNo), ['A', 'B']);
      expect(line.batchAllocations.first.expDate, DateTime(2027, 1, 31));
    });
  });

  test('purchase line dto parses batch fields', () {
    final dto = PurchaseDocumentLineDto.fromJson({
      'id': 'l1',
      'item_id': 'i1',
      'quantity': '1',
      'unit': 'pcs',
      'unit_price': '1',
      'line_total': '1',
      'batch_no': 'B9',
      'exp_date': '2027-05-31',
      'mfg_date': '2026-05-01',
    });
    expect(dto.batchNo, 'B9');
    expect(dto.expDate, '2027-05-31');
    expect(dto.mfgDate, '2026-05-01');
  });
}
