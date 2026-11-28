import 'package:billing_baba/features/documents/application/document_number_preview.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatDocumentNumberPreview', () {
    test('joins prefix and next number', () {
      expect(
        formatDocumentNumberPreview(prefix: 'INV', nextNumber: 5),
        'INV5',
      );
    });

    test('uses number only when prefix empty', () {
      expect(
        formatDocumentNumberPreview(prefix: '  ', nextNumber: 1),
        '1',
      );
    });

    test('clamps non-positive next number', () {
      expect(
        formatDocumentNumberPreview(prefix: 'SO', nextNumber: 0),
        'SO1',
      );
    });
  });

  group('receiptNumberNeedsAutoAllocate', () {
    test('empty and legacy placeholders allocate', () {
      expect(receiptNumberNeedsAutoAllocate(''), isTrue);
      expect(receiptNumberNeedsAutoAllocate('Auto'), isTrue);
      expect(receiptNumberNeedsAutoAllocate('REC-123'), isTrue);
      expect(receiptNumberNeedsAutoAllocate('PO-123'), isTrue);
    });

    test('custom receipt is kept', () {
      expect(receiptNumberNeedsAutoAllocate('PIN9'), isFalse);
      expect(receiptNumberNeedsAutoAllocate('MY-REF'), isFalse);
    });
  });

  group('resolveDocumentNumberDisplay', () {
    test('uses preview for new documents', () {
      expect(
        resolveDocumentNumberDisplay(
          documentId: null,
          currentNumber: 'Auto',
          preview: 'INV3',
        ),
        'INV3',
      );
    });

    test('uses assigned number for existing documents', () {
      expect(
        resolveDocumentNumberDisplay(
          documentId: 'doc-1',
          currentNumber: 'LOCAL-000003',
          preview: 'INV3',
        ),
        'LOCAL-000003',
      );
    });

    test('forceAuto prefers preview even with document id', () {
      expect(
        resolveDocumentNumberDisplay(
          documentId: 'doc-1',
          currentNumber: 'Auto',
          preview: 'INV4',
          forceAuto: true,
        ),
        'INV4',
      );
    });
  });

  group('resolveLocalDocumentNumberForSync', () {
    test('maps formatted numbers back to LOCAL tokens', () {
      expect(
        resolveLocalDocumentNumberForSync(
          storedDocumentNumber: 'INV3',
          documentSeries: 'INV',
        ),
        'LOCAL-000003',
      );
    });

    test('keeps legacy LOCAL tokens', () {
      expect(
        resolveLocalDocumentNumberForSync(
          storedDocumentNumber: 'LOCAL-000010',
          documentSeries: 'INV',
        ),
        'LOCAL-000010',
      );
    });
  });

  group('formatStoredDocumentNumberForDisplay', () {
    test('formats legacy LOCAL tokens with configured prefix', () {
      expect(
        formatStoredDocumentNumberForDisplay(
          documentNumber: 'LOCAL-000002',
          documentSeries: 'INV',
          settings: SaleInvoiceSettings.defaults().copyWith(
            transactionPrefixes: {
              SaleTransactionPrefixType.sale: 'INV',
            },
          ),
        ),
        'INV2',
      );
    });
  });
}
