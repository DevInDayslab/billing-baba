import 'dart:io';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/sync/engine/device_identity.dart';
import 'package:billing_baba/core/sync/engine/sync_coordinator.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/models/sync_state.dart';
import 'package:billing_baba/core/sync/network/sync_api.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/inventory/data/category_sync.dart';
import 'package:billing_baba/features/inventory/data/godown_sync.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_remote_data_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_stock_local_data_source.dart';
import 'package:billing_baba/features/inventory/data/item_local_source.dart';
import 'package:billing_baba/features/inventory/data/item_location_local_source.dart';
import 'package:billing_baba/features/inventory/application/inventory_error_mapper.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:billing_baba/features/inventory/data/item_master_repository.dart';
import 'package:billing_baba/features/inventory/data/item_sync.dart';
import 'package:billing_baba/features/inventory/data/unit_sync.dart';
import 'package:billing_baba/features/inventory/models/requests/item_requests.dart';
import 'package:billing_baba/features/parties/data/party_sync.dart';
import 'package:billing_baba/features/settings/data/business_settings_sync.dart';
import 'package:billing_baba/features/settings/data/tax_rate_sync.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sync_test_session.dart';

class _FakeSyncApi extends SyncApi {
  _FakeSyncApi() : super(Dio());

  Map<String, dynamic> Function(Map<String, dynamic> body)? pushHandler;
  Map<String, dynamic> pullPayload = const {
    'changes': <Map<String, dynamic>>[],
    'next_cursor': 'cursor-after-pull',
    'has_more': false,
  };

  @override
  Future<Map<String, dynamic>> registerDevice({
    required String deviceId,
    required String platform,
    required String appVersion,
    required String deviceName,
  }) async => {'device_id': deviceId};

  @override
  Future<Map<String, dynamic>> status({
    required String deviceId,
    required String appVersion,
  }) async => const {'schema_version': 1, 'protocol_version': 1};

  @override
  Future<Map<String, dynamic>> push({
    required String deviceId,
    required String appVersion,
    required Map<String, dynamic> body,
  }) async {
    if (pushHandler != null) return pushHandler!(body);
    final mutations = (body['mutations'] as List?) ?? const [];
    return {
      'accepted': [
        for (final m in mutations)
          if (m is Map)
            {
              'mutation_id': m['mutation_id'],
              'sync_version': 3,
              'server_updated_at': DateTime.utc(2026, 6).toIso8601String(),
            },
      ],
      'replayed': <Map<String, dynamic>>[],
      'conflicts': <Map<String, dynamic>>[],
      'errors': <Map<String, dynamic>>[],
    };
  }

  @override
  Future<Map<String, dynamic>> pull({
    required String deviceId,
    required String appVersion,
    required String cursor,
    int? limit,
    String? entityTypes,
  }) async => pullPayload;
}

void main() {
  late StorageService storage;
  late AppDatabase db;
  late SyncQueue queue;
  late ItemLocalSource items;
  late ItemMasterRepository repo;
  late SyncMetadataStore metadata;
  late _FakeSyncApi api;
  late SyncCoordinator coordinator;
  late SyncState lastState;

  setUp(() async {
    LicenseMutationGate.instance.setLicensed(true);
    SharedPreferences.setMockInitialValues(syncTestSession('biz-1'));
    final prefs = await SharedPreferences.getInstance();
    storage = StorageService(preferences: prefs);
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db);
    items = ItemLocalSource(db);
    metadata = SyncMetadataStore(storage);
    api = _FakeSyncApi();

    repo = ItemMasterRepository(
      local: items,
      syncQueue: queue,
      remote: InventoryRemoteDataSource(Dio()),
      businessIdReader: () =>
          storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
      deviceIdReader: () => '22222222-2222-2222-2222-222222222222',
      stockLocal: InventoryStockLocalDataSource(db),
      godowns: GodownLocalSource(db),
      itemLocations: ItemLocationLocalSource(db),
    );

    final identity = SyncDeviceIdentity(
      storage,
      packageInfoLoader: () async => PackageInfo(
        appName: 'Billing Baba',
        packageName: 'billing_baba',
        version: '1.0.0',
        buildNumber: '1',
      ),
      platformName: () => 'test',
    );

    coordinator = SyncCoordinator(
      api: api,
      queue: queue,
      identity: identity,
      metadata: metadata,
      storage: storage,
      categorySync: CategorySync(db),
      partySync: PartySync(db),
      itemSync: ItemSync(db),
      unitSync: UnitSync(db),
      taxRateSync: TaxRateSync(db),
      godownSync: GodownSync(db),
      businessSettingsSync: BusinessSettingsSync(db),
    );
    lastState = const SyncState(connectivity: SyncConnectivityStatus.online);
  });

  tearDown(() async {
    coordinator.dispose();
    await db.close();
  });

  Future<void> syncNow() async {
    var state = const SyncState(connectivity: SyncConnectivityStatus.online);
    final result = await coordinator.orchestrate(
      currentState: state,
      emit: (update) => state = update(state),
    );
    lastState = state;
    expect(result, isNotNull);
  }

  test('rejects duplicate item name locally', () async {
    await repo.create(
      const CreateItemRequest(name: 'Widget A', baseUnit: 'piece'),
    );

    expect(
      () => repo.create(
        const CreateItemRequest(name: 'widget a', baseUnit: 'piece'),
      ),
      throwsA(
        isA<InventoryException>().having(
          (e) => e.message,
          'message',
          'Item with this name already exists.',
        ),
      ),
    );

    final listed = await items.listActive('biz-1');
    expect(listed, hasLength(1));
  });

  test(
    'offline create/update/delete writes Drift + pending queue jobs',
    () async {
      final created = await repo.create(
        const CreateItemRequest(name: 'Widget A', baseUnit: 'piece'),
      );
      expect(created.name, 'WIDGET A');

      final listed = await items.listActive('biz-1');
      expect(listed.map((i) => i.name), ['WIDGET A']);

      var pending = await queue.listPending();
      expect(pending, hasLength(1));
      expect(pending.first.entityType, 'items');
      expect(pending.first.operation, SyncQueueOperation.create);
      expect(SyncJob.domainOnly(pending.first.payload)['name'], 'WIDGET A');
      expect(SyncJob.readBaseSyncVersion(pending.first.payload), 0);

      await repo.update(
        created.id,
        const UpdateItemRequest(name: 'Widget A+'),
      );
      pending = await queue.listPending();
      expect(pending, hasLength(2));
      expect(pending.last.operation, SyncQueueOperation.update);
      expect(SyncJob.readBaseSyncVersion(pending.last.payload), 0);

      await repo.softDelete(created.id);
      pending = await queue.listPending();
      expect(pending, hasLength(3));
      expect(pending.last.operation, SyncQueueOperation.delete);

      final active = await items.listActive('biz-1');
      expect(active, isEmpty);
      final row = await items.getById(created.id);
      expect(row!.isDeleted, isTrue);
    },
  );

  test('push accepted updates syncVersion and completes job', () async {
    final created = await repo.create(
      const CreateItemRequest(name: 'Accepted', baseUnit: 'kg'),
    );

    await syncNow();

    expect(await queue.pendingCount(), 0);
    final row = await items.getById(created.id);
    expect(row!.syncVersion, 3);
    expect(lastState.lastResultMessage, contains('push=1'));
    expect(lastState.lifecycle, SyncLifecycleState.idle);
  });

  test('push replayed completes job and applies ack meta', () async {
    final created = await repo.create(
      const CreateItemRequest(name: 'Replay', baseUnit: 'piece'),
    );
    final job = (await queue.listPending()).single;

    api.pushHandler = (body) {
      final mutationId = (body['mutations'] as List).first['mutation_id'];
      return {
        'accepted': <Map<String, dynamic>>[],
        'replayed': [
          {
            'mutation_id': mutationId,
            'sync_version': 5,
            'server_updated_at': DateTime.utc(2026, 7).toIso8601String(),
          },
        ],
        'conflicts': <Map<String, dynamic>>[],
        'errors': <Map<String, dynamic>>[],
      };
    };

    await syncNow();

    expect(job.mutationId, isNotEmpty);
    expect(await queue.pendingCount(), 0);
    final row = await items.getById(created.id);
    expect(row!.syncVersion, 5);
    expect(row.name, 'REPLAY');
  });

  test('repeated CONFLICT keeps local row and retries later', () async {
    final created = await repo.create(
      const CreateItemRequest(name: 'LocalWins', baseUnit: 'piece'),
    );

    api.pushHandler = (body) {
      final mutationId = (body['mutations'] as List).first['mutation_id'];
      return {
        'accepted': <Map<String, dynamic>>[],
        'replayed': <Map<String, dynamic>>[],
        'conflicts': [
          {
            'mutation_id': mutationId,
            'code': 'VERSION_CONFLICT',
            'server_payload': {'name': 'ServerName'},
            'server_sync_version': 9,
          },
        ],
        'errors': <Map<String, dynamic>>[],
      };
    };

    await syncNow();

    final row = await items.getById(created.id);
    expect(row!.name, 'LOCALWINS');
    expect(row.syncVersion, 0);

    final jobs = await (db.select(
      db.syncQueue,
    )..where((t) => t.entityId.equals(created.id))).get();
    expect(jobs, hasLength(1));
    expect(jobs.first.status, SyncQueueStatus.failed.wire);
    expect(jobs.first.nextRetryAt, isNotNull);
    expect(lastState.lastResultMessage, contains('failures=1'));
  });

  test('pull upserts, soft-deletes, and advances cursor', () async {
    await metadata.setPullCursor('cursor-start');
    await metadata.setBootstrappedAt(DateTime.utc(2026));
    await metadata.setLastServerSchemaVersion(1);

    const keepId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
    const deleteId = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

    await items.upsertRow(
      id: deleteId,
      businessId: 'biz-1',
      name: 'Gone',
      syncVersion: 1,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

    api.pullPayload = {
      'changes': [
        {
          'entity_type': 'items',
          'entity_id': keepId,
          'sync_version': 2,
          'updated_at': DateTime.utc(2026, 8).toIso8601String(),
          'is_deleted': false,
          'payload': {
            'name': 'FromServer',
            'base_unit': 'box',
            'item_type': 'product',
            'has_stock_tracking': true,
            'sale_price': '10',
            'purchase_price': '8',
            'is_mrp_only': false,
          },
          'device_id': '33333333-3333-3333-3333-333333333333',
        },
        {
          'entity_type': 'items',
          'entity_id': deleteId,
          'sync_version': 4,
          'updated_at': DateTime.utc(2026, 8, 2).toIso8601String(),
          'is_deleted': true,
          'deleted_at': DateTime.utc(2026, 8, 2).toIso8601String(),
          'payload': {'name': 'Gone'},
        },
      ],
      'next_cursor': 'cursor-after-pull',
      'has_more': false,
    };

    await syncNow();

    final kept = await items.getById(keepId);
    expect(kept!.name, 'FromServer');
    expect(kept.syncVersion, 2);
    expect(kept.isDeleted, isFalse);
    expect(kept.baseUnit, 'box');

    final deleted = await items.getById(deleteId);
    expect(deleted!.isDeleted, isTrue);
    expect(deleted.syncVersion, 4);

    expect(metadata.pullCursor, 'cursor-after-pull');
    expect(lastState.lastResultMessage, contains('pull=1'));
  });

  test(
    'create with opening stock records local quantity and sync payload',
    () async {
      const godownId = '11111111-1111-1111-1111-111111111111';
      await db
          .into(db.godownsLocal)
          .insertOnConflictUpdate(
            GodownsLocalCompanion.insert(
              id: godownId,
              businessId: 'biz-1',
              name: 'Main',
              isDefault: const Value(true),
              syncVersion: const Value(1),
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          );

      final created = await repo.create(
        const CreateItemRequest(
          name: 'With Opening',
          baseUnit: 'piece',
          openingQuantity: '12',
          openingCostPerUnit: '8',
          openingGodownId: godownId,
        ),
      );

      expect(created.openingStock?.totalQuantity, '12');

      final stockLocal = InventoryStockLocalDataSource(db);
      final qty = await stockLocal.totalQuantityForItem(
        businessId: 'biz-1',
        itemId: created.id,
      );
      expect(qty, 12);

      final pending = await queue.listPending();
      expect(pending, hasLength(1));
      expect(
        SyncJob.domainOnly(pending.first.payload)['opening_quantity'],
        '12',
      );
    },
  );

  test('items and pending jobs persist across DB reopen', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final dir = await Directory.systemTemp.createTemp('bb-item-persist-');
    final path = '${dir.path}/test.sqlite';

    Future<AppDatabase> openDb() async {
      return AppDatabase(NativeDatabase(File(path)));
    }

    final db1 = await openDb();
    final queue1 = SyncQueue(db1);
    final items1 = ItemLocalSource(db1);
    final repo1 = ItemMasterRepository(
      local: items1,
      syncQueue: queue1,
      remote: InventoryRemoteDataSource(Dio()),
      businessIdReader: () => 'biz-1',
      stockLocal: InventoryStockLocalDataSource(db1),
      godowns: GodownLocalSource(db1),
      itemLocations: ItemLocationLocalSource(db1),
    );

    final created = await repo1.create(
      const CreateItemRequest(name: 'Persisted', baseUnit: 'piece'),
    );
    await db1.close();

    final db2 = await openDb();
    final queue2 = SyncQueue(db2);
    final items2 = ItemLocalSource(db2);

    final listed = await items2.listActive('biz-1');
    expect(listed.single.id, created.id);
    expect(listed.single.name, 'PERSISTED');

    final pending = await queue2.listPending();
    expect(pending, hasLength(1));
    expect(pending.single.entityId, created.id);
    expect(pending.single.entityType, 'items');

    await db2.close();
    await dir.delete(recursive: true);
  });

  test('item update persists rack location locally for edit hydrate', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final queue = SyncQueue(db);
    final items = ItemLocalSource(db);
    final locations = ItemLocationLocalSource(db);
    await db
        .into(db.godownsLocal)
        .insertOnConflictUpdate(
          GodownsLocalCompanion.insert(
            id: 'godown-1',
            businessId: 'biz-1',
            name: 'Main',
            isDefault: const Value(true),
            syncVersion: const Value(1),
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        );

    final repo = ItemMasterRepository(
      local: items,
      syncQueue: queue,
      remote: InventoryRemoteDataSource(Dio()),
      businessIdReader: () => 'biz-1',
      deviceIdReader: () => '22222222-2222-2222-2222-222222222222',
      stockLocal: InventoryStockLocalDataSource(db),
      godowns: GodownLocalSource(db),
      itemLocations: locations,
    );

    final created = await repo.create(
      const CreateItemRequest(
        name: 'Rack Item',
        baseUnit: 'Pcs',
        location: CreateItemLocationRequest(
          godownId: 'godown-1',
          rack: 'A-12',
        ),
      ),
    );

    final detail = await repo.getActive(created.id);
    expect(detail?.locations, hasLength(1));
    expect(detail?.locations.first.rack, 'A-12');

    final stored = await locations.listForItem(
      businessId: 'biz-1',
      itemId: created.id,
    );
    expect(stored.single.rack, 'A-12');

    await db.close();
  });
}
