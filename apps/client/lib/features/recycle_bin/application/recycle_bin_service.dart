import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/recycle_bin/application/transaction_lifecycle_service.dart';
import 'package:billing_baba/features/recycle_bin/data/recycle_bin_local_data_source.dart';
import 'package:billing_baba/features/recycle_bin/data/recycle_bin_remote_data_source.dart';
import 'package:billing_baba/features/recycle_bin/models/recycle_bin_item.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final recycleBinServiceProvider = FutureProvider<RecycleBinService>((
  ref,
) async {
  final api = await ref.watch(apiClientProvider.future);
  return RecycleBinService(
    remote: RecycleBinRemoteDataSource(api.dio),
    local: RecycleBinLocalDataSource(ref.watch(appDatabaseProvider)),
    lifecycle: ref.watch(transactionLifecycleServiceProvider),
    syncQueue: ref.watch(syncQueueProvider),
  );
});

class RecycleBinService {
  RecycleBinService({
    required RecycleBinRemoteDataSource remote,
    required RecycleBinLocalDataSource local,
    required TransactionLifecycleService lifecycle,
    required SyncQueue syncQueue,
  }) : _remote = remote,
       _local = local,
       _lifecycle = lifecycle,
       _syncQueue = syncQueue;

  final RecycleBinRemoteDataSource _remote;
  final RecycleBinLocalDataSource _local;
  final TransactionLifecycleService _lifecycle;
  final SyncQueue _syncQueue;

  static const _maxRemotePages = 20;
  static const _remotePageSize = 100;

  /// Entity types the server owns outright (no local table). Restore and
  /// purge for these go straight to the API.
  static const _serverOnlyTypes = {'payment'};

  /// The bin is this device's own view first (so it works offline and shows
  /// deletes that have not synced yet), topped up with what only the server
  /// knows about (payments, deletes from other devices not pulled yet).
  Future<List<RecycleBinItem>> list({required String businessId}) async {
    final byKey = <String, RecycleBinItem>{
      for (final item in await _local.listDeleted(businessId: businessId))
        item.key: item,
    };

    final remote = await _tryListRemote();
    if (remote.isNotEmpty) {
      final hidden = await _pendingLifecycleKeys(businessId);
      for (final item in remote) {
        if (hidden.contains(item.key)) continue;
        byKey.putIfAbsent(item.key, () => item);
      }
    }

    return byKey.values.toList()
      ..sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
  }

  Future<List<RecycleBinItem>> _tryListRemote() async {
    final items = <RecycleBinItem>[];
    try {
      for (var page = 1; page <= _maxRemotePages; page++) {
        final result = await _remote.list(page: page, limit: _remotePageSize);
        items.addAll(result.items);
        if (result.items.length < _remotePageSize ||
            items.length >= result.total) {
          break;
        }
      }
    } on Object {
      // Offline or API unavailable: the local view is still complete for
      // everything this device knows about.
      return items;
    }
    return items;
  }

  /// Items whose restore/purge is queued but not yet confirmed. The server
  /// still lists them, so they must not reappear in the bin meanwhile.
  Future<Set<String>> _pendingLifecycleKeys(String businessId) async {
    final jobs = await _syncQueue.listUnresolved(businessId: businessId);
    return {
      for (final job in jobs)
        if (job.kind == SyncQueueKind.command &&
            (job.payload['command'] == 'restore_transaction' ||
                job.payload['command'] == 'purge_transaction') &&
            job.payload['entity_type'] != null &&
            job.payload['entity_id'] != null)
          '${job.payload['entity_type']}:${job.payload['entity_id']}',
    };
  }

  Future<void> restore(RecycleBinItem item) {
    if (_serverOnlyTypes.contains(item.entityType)) {
      return _remote.restore(
        entityType: item.entityType,
        entityId: item.entityId,
      );
    }
    return _lifecycle.restoreTransaction(
      entityType: item.entityType,
      entityId: item.entityId,
    );
  }

  Future<void> purge(RecycleBinItem item) {
    if (_serverOnlyTypes.contains(item.entityType)) {
      return _remote.purge(
        entityType: item.entityType,
        entityId: item.entityId,
      );
    }
    return _lifecycle.purgeTransaction(
      entityType: item.entityType,
      entityId: item.entityId,
    );
  }
}
