import 'package:billing_baba/features/purchases/data/purchase_document_payload_builder.dart';
import 'package:billing_baba/features/purchases/models/purchase_bill_form_model.dart';
import 'package:billing_baba/features/sales/data/sales_document_payload_builder.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const saleLine = SaleLineItem(
    id: 'l1',
    qty: 1,
    pricePerUnit: 118, // tax-inclusive: 100 + 18 GST
    taxPercent: 18,
  );
  const purchaseLine = PurchaseLineItem(
    id: 'l1',
    qty: 1,
    pricePerUnit: 118, // tax-inclusive: 100 + 18 GST
    taxPercent: 18,
  );

  group('sale line payload', () {
    Map<String, dynamic> build({required bool interState}) =>
        buildSalesLineRowPayload(
          salesDocumentId: 's1',
          itemId: 'i1',
          item: saleLine,
          sortOrder: 0,
          taxOption: 'NONE',
          isInterState: interState,
        );

    test('intra-state sale splits CGST and SGST', () {
      final payload = build(interState: false);
      expect(payload['tax_type'], 'cgst_sgst');
      expect(payload['cgst_amount'], '9.00');
      expect(payload['sgst_amount'], '9.00');
      expect(payload['igst_amount'], '0.00');
    });

    test('inter-state sale charges IGST only', () {
      final payload = build(interState: true);
      expect(payload['tax_type'], 'igst');
      expect(payload['cgst_amount'], '0.00');
      expect(payload['sgst_amount'], '0.00');
      expect(payload['igst_amount'], '18.00');
    });
  });

  group('purchase line payload', () {
    Map<String, dynamic> build({required bool interState}) =>
        buildPurchaseLineRowPayload(
          purchaseDocumentId: 'p1',
          itemId: 'i1',
          item: purchaseLine,
          sortOrder: 0,
          isInterState: interState,
        );

    test('intra-state purchase splits CGST and SGST', () {
      final payload = build(interState: false);
      expect(payload['tax_type'], 'cgst_sgst');
      expect(payload['cgst_amount'], '9.00');
      expect(payload['igst_amount'], '0.00');
    });

    test('inter-state purchase charges IGST only', () {
      final payload = build(interState: true);
      expect(payload['tax_type'], 'igst');
      expect(payload['cgst_amount'], '0.00');
      expect(payload['sgst_amount'], '0.00');
      expect(payload['igst_amount'], '18.00');
    });
  });
}
