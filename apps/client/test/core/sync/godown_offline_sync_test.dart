import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/sync/engine/device_identity.dart';
import 'package:billing_baba/core/sync/engine/sync_coordinator.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/core/sync/models/sync_state.dart';
import 'package:billing_baba/core/sync/network/sync_api.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/inventory/data/category_sync.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/inventory/data/godown_master_repository.dart';
import 'package:billing_baba/features/inventory/data/godown_sync.dart';
import 'package:billing_baba/features/inventory/data/inventory_remote_data_source.dart';
import 'package:billing_baba/features/inventory/data/item_sync.dart';
import 'package:billing_baba/features/inventory/data/unit_sync.dart';
import 'package:billing_baba/features/inventory/models/requests/godown_requests.dart';
import 'package:billing_baba/features/parties/data/party_sync.dart';
import 'package:billing_baba/features/settings/data/business_settings_sync.dart';
import 'package:billing_baba/features/settings/data/tax_rate_sync.dart';
import 'package:dio/dio.dart';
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
  late GodownLocalSource godowns;
  late GodownMasterRepository repo;
  late SyncMetadataStore metadata;
  late _FakeSyncApi api;
  late SyncCoordinator coordinator;

  setUp(() async {
    SharedPreferences.setMockInitialValues(syncTestSession('biz-1'));
    final prefs = await SharedPreferences.getInstance();
    storage = StorageService(preferences: prefs);
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db);
    godowns = GodownLocalSource(db);
    metadata = SyncMetadataStore(storage);
    api = _FakeSyncApi();
    repo = GodownMasterRepository(
      local: godowns,
      syncQueue: queue,
      remote: InventoryRemoteDataSource(Dio()),
      businessIdReader: () =>
          storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
      deviceIdReader: () => '22222222-2222-2222-2222-222222222222',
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
  });

  tearDown(() async {
    coordinator.dispose();
    await db.close();
  });

  Future<void> syncNow() async {
    var state = const SyncState(connectivity: SyncConnectivityStatus.online);
    await coordinator.orchestrate(
      currentState: state,
      emit: (u) => state = u(state),
    );
  }

  test('offline CRUD + push ACK + conflict + pull', () async {
    final created = await repo.create(
      const CreateGodownRequest(name: 'Main', address: 'A1'),
    );
    expect(created.name, 'Main');
    expect((await queue.listPending()).single.entityType, 'godowns');
    await repo.update(created.id, const UpdateGodownRequest(name: 'Main WH'));
    await repo.softDelete(created.id);
    expect((await godowns.getById(created.id))!.isDeleted, isTrue);

    final alive = await repo.create(const CreateGodownRequest(name: 'Store'));
    await syncNow();
    expect((await godowns.getById(alive.id))!.syncVersion, 3);

    final conflicted = await repo.create(
      const CreateGodownRequest(name: 'LocalG'),
    );
    api.pushHandler = (body) {
      final mid = (body['mutations'] as List).first['mutation_id'];
      return {
        'accepted': <Map<String, dynamic>>[],
        'replayed': <Map<String, dynamic>>[],
        'conflicts': [
          {
            'mutation_id': mid,
            'code': 'VERSION_CONFLICT',
            'server_payload': {'name': 'Srv'},
            'server_sync_version': 9,
          },
        ],
        'errors': <Map<String, dynamic>>[],
      };
    };
    await syncNow();
    expect((await godowns.getById(conflicted.id))!.name, 'LocalG');

    await metadata.setPullCursor('c');
    await metadata.setBootstrappedAt(DateTime.utc(2026));
    await metadata.setLastServerSchemaVersion(1);
    const id = 'dddddddd-dddd-dddd-dddd-dddddddddddd';
    api.pushHandler = null;
    api.pullPayload = {
      'changes': [
        {
          'entity_type': 'godowns',
          'entity_id': id,
          'sync_version': 2,
          'updated_at': DateTime.utc(2026, 8).toIso8601String(),
          'is_deleted': false,
          'payload': {
            'name': 'PulledGodown',
            'address': 'B2',
            'is_default': true,
          },
        },
      ],
      'next_cursor': 'cursor-after-pull',
      'has_more': false,
    };
    await syncNow();
    expect((await godowns.getById(id))!.name, 'PulledGodown');
    expect((await godowns.getById(id))!.isDefault, isTrue);
  });
}
