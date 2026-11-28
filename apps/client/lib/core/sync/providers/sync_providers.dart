import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/sync/engine/connectivity_monitor.dart';
import 'package:billing_baba/core/sync/engine/device_identity.dart';
import 'package:billing_baba/core/sync/engine/sync_coordinator.dart';
import 'package:billing_baba/core/sync/engine/sync_coordinator_factory.dart';
import 'package:billing_baba/core/sync/engine/sync_engine.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/core/sync/engine/sync_scheduler.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/models/sync_state.dart';
import 'package:billing_baba/core/sync/network/sync_api.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final connectivityMonitorProvider = Provider<ConnectivityMonitor>((ref) {
  final monitor = ConnectivityMonitor();
  ref.onDispose(monitor.dispose);
  return monitor;
});

final syncQueueProvider = Provider<SyncQueue>((ref) {
  return SyncQueue(ref.watch(appDatabaseProvider));
});

final syncPendingCountProvider = StreamProvider<int>((ref) {
  final storageAsync = ref.watch(storageServiceProvider);
  return storageAsync.when(
    data: (storage) {
      final businessId = storage.read(StorageKeys.lastOpenedBusinessId);
      return ref
          .watch(syncQueueProvider)
          .streamPendingCount(businessId: businessId);
    },
    loading: () => ref.watch(syncQueueProvider).streamPendingCount(),
    error: (_, _) => ref.watch(syncQueueProvider).streamPendingCount(),
  );
});

final syncPendingJobsProvider = StreamProvider<List<SyncJob>>((ref) {
  final storageAsync = ref.watch(storageServiceProvider);
  return storageAsync.when(
    data: (storage) {
      final businessId = storage.read(StorageKeys.lastOpenedBusinessId);
      return ref.watch(syncQueueProvider).watchPending(businessId: businessId);
    },
    loading: () => ref.watch(syncQueueProvider).watchPending(),
    error: (_, _) => ref.watch(syncQueueProvider).watchPending(),
  );
});

/// Changes the server has not confirmed, including blocked ones.
final syncOutstandingJobsProvider = StreamProvider<List<SyncJob>>((ref) {
  final storage = ref.watch(storageServiceProvider).value;
  return ref
      .watch(syncQueueProvider)
      .watchUnresolved(
        businessId: storage?.read(StorageKeys.lastOpenedBusinessId),
      );
});

final syncSchedulerProvider = Provider<SyncScheduler>((ref) {
  final scheduler = SyncScheduler(periodicInterval: kForegroundSyncInterval);
  ref.onDispose(scheduler.dispose);
  return scheduler;
});

final syncApiProvider = FutureProvider<SyncApi>((ref) async {
  final apiClient = await ref.watch(apiClientProvider.future);
  return SyncApi(apiClient.dio);
});

final syncDeviceIdentityProvider = FutureProvider<SyncDeviceIdentity>((
  ref,
) async {
  final storage = await ref.watch(storageServiceProvider.future);
  return SyncDeviceIdentity(storage);
});

final syncMetadataStoreProvider = FutureProvider<SyncMetadataStore>((
  ref,
) async {
  final storage = await ref.watch(storageServiceProvider.future);
  return SyncMetadataStore(storage);
});

final syncCoordinatorProvider = FutureProvider<SyncCoordinator>((ref) async {
  final api = await ref.watch(syncApiProvider.future);
  final storage = await ref.watch(storageServiceProvider.future);
  final identity = await ref.watch(syncDeviceIdentityProvider.future);
  final metadata = await ref.watch(syncMetadataStoreProvider.future);
  final db = ref.watch(appDatabaseProvider);
  return buildSyncCoordinator(
    api: api,
    queue: ref.watch(syncQueueProvider),
    identity: identity,
    metadata: metadata,
    storage: storage,
    db: db,
  );
});

final syncEngineProvider = FutureProvider<SyncEngine>((ref) async {
  final coordinator = await ref.watch(syncCoordinatorProvider.future);
  final queue = ref.watch(syncQueueProvider);
  final engine = SyncEngine(
    connectivityMonitor: ref.watch(connectivityMonitorProvider),
    scheduler: ref.watch(syncSchedulerProvider),
    coordinator: coordinator,
    // Not filtered by business: the engine outlives a company switch.
    localChanges: () => queue.watchPending().map(
      (jobs) => {for (final job in jobs) job.mutationId},
    ),
  );

  ref.onDispose(engine.dispose);

  return engine;
});

final syncStateProvider = StreamProvider<SyncState>((ref) async* {
  final engine = await ref.watch(syncEngineProvider.future);
  yield engine.state;
  yield* engine.stateChanges;
});

final connectivityStatusProvider = StreamProvider<SyncConnectivityStatus>((
  ref,
) async* {
  final monitor = ref.watch(connectivityMonitorProvider);
  yield monitor.status;
  yield* monitor.onStatusChanged;
});
