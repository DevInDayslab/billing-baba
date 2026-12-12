import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:billing_baba/features/recycle_bin/application/recycle_bin_service.dart';
import 'package:billing_baba/features/recycle_bin/application/transaction_lifecycle_service.dart';
import 'package:billing_baba/features/recycle_bin/data/recycle_bin_local_data_source.dart';
import 'package:billing_baba/features/recycle_bin/data/recycle_bin_remote_data_source.dart';
import 'package:billing_baba/features/recycle_bin/models/recycle_bin_item.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _biz = 'biz-1';

class _FakeRemote extends RecycleBinRemoteDataSource {
  _FakeRemote(this.items, {this.fail = false}) : super(Dio());

  final List<RecycleBinItem> items;
  final bool fail;
  final calls = <String>[];

  @override
  Future<({List<RecycleBinItem> items, int total})> list({
    int page = 1,
    int limit = 50,
    String? entityType,
  }) async {
    if (fail) throw DioException(requestOptions: RequestOptions());
    return (items: items, total: items.length);
  }

  @override
  Future<void> restore({
    required String entityType,
    required String entityId,
  }) async => calls.add('restore:$entityType:$entityId');

  @override
  Future<void> purge({
    required String entityType,
    required String entityId,
  }) async => calls.add('purge:$entityType:$entityId');
}

RecycleBinItem _remoteItem(String type, String id) => RecycleBinItem(
  entityType: type,
  entityId: id,
  label: 'remote $id',
  deletedAt: DateTime.now().toUtc(),
  daysRemaining: 10,
);

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    LicenseMutationGate.instance.setLicensed(true);
    db = AppDatabase(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentBusinessProvider.overrideWithValue(
          const BusinessProfileModel(id: _biz, name: 'Shop'),
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<void> insertSale(
    String id, {
    String status = 'finalized',
    bool deleted = false,
    DateTime? deletedAt,
    String? partyId,
  }) {
    return db
        .into(db.salesDocumentsLocal)
        .insert(
          SalesDocumentsLocalCompanion.insert(
            id: id,
            businessId: _biz,
            documentType: 'tax_invoice',
            status: Value(status),
            documentNumber: Value('INV-$id'),
            documentSeries: 'INV',
            partyId: Value(partyId),
            totalAmount: const Value('500'),
            documentDate: '2026-01-15',
            isDeleted: Value(deleted),
            deletedAt: Value(deletedAt),
            createdAt: DateTime.utc(2026, 1, 15),
            updatedAt: DateTime.utc(2026, 1, 15),
          ),
        );
  }

  Future<void> insertExpense(String id, {bool deleted = false}) {
    return db
        .into(db.expensesLocal)
        .insert(
          ExpensesLocalCompanion.insert(
            id: id,
            businessId: _biz,
            categoryId: 'cat',
            amount: '40',
            expenseDate: '2026-02-01',
            isDeleted: Value(deleted),
            deletedAt: Value(deleted ? DateTime.now().toUtc() : null),
            createdAt: DateTime.utc(2026, 2),
            updatedAt: DateTime.utc(2026, 2),
          ),
        );
  }

  RecycleBinService buildService(_FakeRemote remote) => RecycleBinService(
    remote: remote,
    local: RecycleBinLocalDataSource(db),
    lifecycle: container.read(transactionLifecycleServiceProvider),
    syncQueue: SyncQueue(db),
  );

  group('RecycleBinItem', () {
    test('daysLeft rounds up and never goes negative', () {
      final now = DateTime.utc(2026, 6, 1);
      expect(RecycleBinItem.daysLeft(now, now), 90);
      expect(
        RecycleBinItem.daysLeft(
          now.subtract(const Duration(days: 89, hours: 1)),
          now,
        ),
        1,
      );
      expect(
        RecycleBinItem.daysLeft(now.subtract(const Duration(days: 91)), now),
        0,
      );
    });
  });

  group('local list', () {
    test(
      'lists every local type with party names, skipping drafts and expired',
      () async {
        await db
            .into(db.partiesLocal)
            .insert(
              PartiesLocalCompanion.insert(
                id: 'p1',
                businessId: _biz,
                name: 'Acme',
                createdAt: DateTime.utc(2026),
                updatedAt: DateTime.utc(2026),
              ),
            );
        final now = DateTime.now().toUtc();
        await insertSale('s1', deleted: true, deletedAt: now, partyId: 'p1');
        await insertSale(
          'draft',
          status: 'draft',
          deleted: true,
          deletedAt: now,
        );
        await insertSale(
          'old',
          deleted: true,
          deletedAt: now.subtract(const Duration(days: 120)),
        );
        await insertSale('live');
        await insertExpense('e1', deleted: true);

        final items = await RecycleBinLocalDataSource(
          db,
        ).listDeleted(businessId: _biz);

        expect(items.map((i) => i.key).toSet(), {
          'sales_document:s1',
          'expense:e1',
        });
        expect(items.firstWhere((i) => i.entityId == 's1').partyName, 'Acme');
        expect(items.every((i) => i.daysRemaining == 90), isTrue);
      },
    );
  });

  group('lifecycle', () {
    test(
      'delete, restore and purge update local rows and queue commands',
      () async {
        await insertExpense('e1');
        final lifecycle = container.read(transactionLifecycleServiceProvider);
        final queue = SyncQueue(db);

        await lifecycle.deleteTransaction(
          entityType: 'expense',
          entityId: 'e1',
        );
        var row = await (db.select(db.expensesLocal)).getSingle();
        expect(row.isDeleted, isTrue);
        expect(row.deletedAt, isNotNull);

        await lifecycle.restoreTransaction(
          entityType: 'expense',
          entityId: 'e1',
        );
        row = await (db.select(db.expensesLocal)).getSingle();
        expect(row.isDeleted, isFalse);
        expect(row.deletedAt, isNull);

        await lifecycle.deleteTransaction(
          entityType: 'expense',
          entityId: 'e1',
        );
        await lifecycle.purgeTransaction(
          entityType: 'expense',
          entityId: 'e1',
        );
        expect(await db.select(db.expensesLocal).get(), isEmpty);

        final commands = (await queue.listUnresolved(
          businessId: _biz,
        )).map((j) => j.payload['command']).toList();
        expect(commands, [
          'delete_transaction',
          'restore_transaction',
          'delete_transaction',
          'purge_transaction',
        ]);
      },
    );

    test('restoring a deleted sale puts its stock back', () async {
      await insertSale('s1');
      await db
          .into(db.stockLevelsLocal)
          .insert(
            StockLevelsLocalCompanion.insert(
              id: 'sl1',
              businessId: _biz,
              itemId: 'item',
              godownId: 'g1',
              currentQuantity: const Value('5'),
              availableQuantity: const Value('5'),
              updatedAt: DateTime.utc(2026),
            ),
          );
      await db
          .into(db.inventoryMovementsLocal)
          .insert(
            InventoryMovementsLocalCompanion.insert(
              id: 'm1',
              businessId: _biz,
              itemId: 'item',
              godownId: 'g1',
              documentId: const Value('s1'),
              movementType: 'sale',
              quantity: '-5',
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          );
      final lifecycle = container.read(transactionLifecycleServiceProvider);

      Future<String> qty() async =>
          (await db.select(db.stockLevelsLocal).getSingle()).currentQuantity;

      await lifecycle.deleteTransaction(
        entityType: 'sales_document',
        entityId: 's1',
      );
      expect(double.parse(await qty()), 10);

      await lifecycle.restoreTransaction(
        entityType: 'sales_document',
        entityId: 's1',
      );
      expect(double.parse(await qty()), 5);
      final movement = await db.select(db.inventoryMovementsLocal).getSingle();
      expect(movement.isDeleted, isFalse);
    });
  });

  group('service', () {
    test(
      'merges server-only items and hides ones with a pending restore',
      () async {
        await insertExpense('e1', deleted: true);
        await insertExpense('e2', deleted: true);
        final remote = _FakeRemote([
          _remoteItem('payment', 'pay1'),
          _remoteItem('expense', 'e2'),
        ]);
        final service = buildService(remote);

        var items = await service.list(businessId: _biz);
        expect(items.map((i) => i.key).toSet(), {
          'expense:e1',
          'expense:e2',
          'payment:pay1',
        });

        // Restore e2 offline-first: queued, so the (stale) server row must not
        // bring it back.
        await service.restore(items.firstWhere((i) => i.entityId == 'e2'));
        items = await service.list(businessId: _biz);
        expect(items.map((i) => i.key).toSet(), {
          'expense:e1',
          'payment:pay1',
        });
      },
    );

    test('works from local data when the server is unreachable', () async {
      await insertExpense('e1', deleted: true);
      final service = buildService(_FakeRemote(const [], fail: true));
      final items = await service.list(businessId: _biz);
      expect(items.map((i) => i.key), ['expense:e1']);
    });

    test('payments restore and purge go straight to the server', () async {
      final remote = _FakeRemote(const []);
      final service = buildService(remote);
      final item = _remoteItem('payment', 'pay1');

      await service.restore(item);
      await service.purge(item);

      expect(remote.calls, ['restore:payment:pay1', 'purge:payment:pay1']);
      expect(await SyncQueue(db).listUnresolved(businessId: _biz), isEmpty);
    });
  });
}
