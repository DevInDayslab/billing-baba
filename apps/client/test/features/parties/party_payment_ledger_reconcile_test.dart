import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/parties/data/party_payment_ledger_local_sync.dart';
import 'package:billing_baba/features/purchases/data/purchase_local_data_source.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/models/requests/sales_requests.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const _business = 'b0000000-0000-4000-8000-000000000001';
const _party = 'p0000000-0000-4000-8000-000000000001';

PaymentDto _payment(String id, {required String direction, DateTime? at}) {
  final stamp = (at ?? DateTime.utc(2026, 11, 1)).toIso8601String();
  return PaymentDto(
    id: id,
    partyId: _party,
    direction: direction,
    amount: '100.0000',
    discountAmount: '0',
    paymentMode: 'cash',
    paymentDate: stamp,
    referenceNumber: 'REF-$id',
    createdAt: stamp,
    updatedAt: stamp,
    allocations: const [],
  );
}

void main() {
  group('CreatePaymentRequest', () {
    test('round-trips through JSON with its client id', () {
      const request = CreatePaymentRequest(
        id: 'c0000000-0000-4000-8000-000000000009',
        partyId: _party,
        direction: 'received',
        amount: '250.0000',
        paymentMode: 'upi',
        referenceNumber: 'PIN9',
        allocations: [
          PaymentAllocationRequest(
            salesDocumentId: 's0000000-0000-4000-8000-000000000001',
            allocatedAmount: '250.0000',
          ),
        ],
      );

      final restored = CreatePaymentRequest.fromJson(request.toJson());

      expect(restored.toJson(), request.toJson());
      expect(restored.toJson()['id'], request.id);
    });

    test('withId keeps every field and sets the id', () {
      const request = CreatePaymentRequest(
        partyId: _party,
        direction: 'paid',
        amount: '10.0000',
        paymentMode: 'cash',
        notes: 'n',
      );
      final withId = request.withId('x');
      expect(withId.toJson(), {...request.toJson(), 'id': 'x'});
    });
  });

  group('removeStaleMirrors', () {
    late AppDatabase db;
    late PartyPaymentLedgerLocalSync sync;
    late SalesLocalDataSource salesLocal;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      salesLocal = SalesLocalDataSource(db);
      sync = PartyPaymentLedgerLocalSync(
        salesLocal: salesLocal,
        purchaseLocal: PurchaseLocalDataSource(db),
      );
    });

    tearDown(() => db.close());

    Future<Set<String>> liveIds() async => {
      for (final row in await salesLocal.listLiveIdsByType(
        businessId: _business,
        documentType: PartyPaymentLedgerLocalSync.paymentInDocumentType,
      ))
        row.id,
    };

    test('drops copies missing on the server, keeps pending and fresh ones',
        () async {
      final listedAt = DateTime.utc(2026, 12, 3, 12);
      for (final payment in [
        _payment('on-server', direction: 'received'),
        _payment('deleted-elsewhere', direction: 'received'),
        _payment('waiting-to-upload', direction: 'received'),
        // Saved while the list was loading: not on the list yet.
        _payment('just-saved', direction: 'received', at: listedAt),
      ]) {
        await sync.upsertFromPaymentDto(businessId: _business, payment: payment);
      }

      final removed = await sync.removeStaleMirrors(
        businessId: _business,
        direction: 'received',
        serverIds: {'on-server'},
        pendingIds: {'waiting-to-upload'},
        listedAt: listedAt,
      );

      expect(removed, 1);
      expect(await liveIds(), {'on-server', 'waiting-to-upload', 'just-saved'});
    });

    test('only touches the given direction', () async {
      await sync.upsertFromPaymentDto(
        businessId: _business,
        payment: _payment('payment-in', direction: 'received'),
      );

      final removed = await sync.removeStaleMirrors(
        businessId: _business,
        direction: 'paid',
        serverIds: const {},
        pendingIds: const {},
        listedAt: DateTime.utc(2026, 12, 3),
      );

      expect(removed, 0);
      expect(await liveIds(), {'payment-in'});
    });
  });
}
