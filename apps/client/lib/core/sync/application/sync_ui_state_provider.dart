import 'dart:async';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/sync/application/sync_activity_log.dart';
import 'package:billing_baba/core/sync/application/sync_ui_state.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/models/sync_state.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/command_sync/application/command_sync_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final manualSyncVisualStateProvider =
    NotifierProvider<ManualSyncVisualStateNotifier, ManualSyncVisualState>(
      ManualSyncVisualStateNotifier.new,
    );

class ManualSyncVisualStateNotifier extends Notifier<ManualSyncVisualState> {
  Timer? _resetTimer;

  @override
  ManualSyncVisualState build() {
    ref.onDispose(() => _resetTimer?.cancel());

    ref.listen(syncStateProvider, (previous, next) {
      next.whenData((state) {
        final prevLifecycle = previous?.asData?.value.lifecycle;

        // Show the spinner for the first sync after launch only. Later
        // background passes (every ~2 min) run silently; the spinner is for a
        // manual tap or the initial load.
        if (state.lifecycle == SyncLifecycleState.syncing &&
            state.lastSyncTime == null &&
            this.state != ManualSyncVisualState.syncing) {
          setSyncing();
        }

        if (prevLifecycle == SyncLifecycleState.syncing &&
            state.lifecycle == SyncLifecycleState.idle) {
          final failed = state.errorMessage?.isNotEmpty ?? false;
          if (failed) {
            if (this.state != ManualSyncVisualState.failed) {
              setFailed();
            }
            return;
          }
          if (this.state == ManualSyncVisualState.syncing) {
            setCompleted();
          }
        }

        if (state.lifecycle == SyncLifecycleState.failed &&
            prevLifecycle != SyncLifecycleState.failed) {
          setFailed();
        }

        // A sync that could not reach the server ends offline: stop the
        // spinner; the cloud icon already says the app is offline.
        if (prevLifecycle == SyncLifecycleState.syncing &&
            state.lifecycle == SyncLifecycleState.offline &&
            this.state == ManualSyncVisualState.syncing) {
          setFailed();
        }
      });
    });

    return ManualSyncVisualState.idle;
  }

  void setSyncing() {
    _resetTimer?.cancel();
    state = ManualSyncVisualState.syncing;
  }

  void setCompleted() {
    _resetTimer?.cancel();
    state = ManualSyncVisualState.completed;
    _resetTimer = Timer(const Duration(seconds: 2), () {
      if (ref.mounted) state = ManualSyncVisualState.idle;
    });
  }

  void setFailed() {
    _resetTimer?.cancel();
    state = ManualSyncVisualState.failed;
    _resetTimer = Timer(const Duration(seconds: 3), () {
      if (ref.mounted) state = ManualSyncVisualState.idle;
    });
  }

  Future<void> syncNow() async {
    if (state == ManualSyncVisualState.syncing) return;
    setSyncing();
    final log = ref.read(syncActivityLogProvider.notifier);
    log.add('Sync requested');

    try {
      final engine = await ref.read(commandAwareSyncEngineProvider.future);
      final startedAt = DateTime.now();
      final result = await engine.syncNow();
      if (!ref.mounted) return;
      final duration = DateTime.now().difference(startedAt);

      if (result.success) {
        setCompleted();
        log.add(
          result.message ?? 'Sync complete',
          kind: SyncActivityKind.success,
        );
        if (result.acceptedCount > 0) {
          log.add(
            'Uploaded ${result.acceptedCount} row(s)',
            kind: SyncActivityKind.success,
          );
        }
        ref.read(_lastSyncDurationNotifierProvider.notifier).set(duration);
      } else {
        setFailed();
        log.add(
          result.message ?? 'Sync failed',
          kind: SyncActivityKind.error,
        );
      }
    } on Object catch (error) {
      setFailed();
      log.add('Sync failed: $error', kind: SyncActivityKind.error);
    }
  }
}

final _lastSyncDurationNotifierProvider =
    NotifierProvider<_LastSyncDurationNotifier, Duration?>(
      _LastSyncDurationNotifier.new,
    );

class _LastSyncDurationNotifier extends Notifier<Duration?> {
  @override
  Duration? build() => null;

  void set(Duration? duration) => state = duration;
}

final syncActivityWatcherProvider = Provider<void>((ref) {
  SyncLifecycleState? lastLifecycle;
  int? lastPendingCount;
  String? lastResultMessage;
  void recordFromState(SyncState state, int pendingCount) {
    final log = ref.read(syncActivityLogProvider.notifier);

    if (lastLifecycle != state.lifecycle) {
      switch (state.lifecycle) {
        case SyncLifecycleState.syncing:
          // Background passes run every few seconds; only transfers are news.
          break;
        case SyncLifecycleState.offline:
          log.add('Waiting for connection', kind: SyncActivityKind.warning);
        case SyncLifecycleState.failed:
          if (state.errorMessage != null && state.errorMessage!.isNotEmpty) {
            log.add(state.errorMessage!, kind: SyncActivityKind.error);
          }
        case SyncLifecycleState.idle:
          final message = state.lastResultMessage;
          if (lastLifecycle == SyncLifecycleState.syncing &&
              message != null &&
              message != lastResultMessage) {
            lastResultMessage = message;
            if (message.contains('push=') && !message.contains('push=0,')) {
              log.add('Uploaded local changes', kind: SyncActivityKind.success);
            }
            if (state.lastDownloadedCount > 0) {
              log.add('Downloaded updates', kind: SyncActivityKind.success);
            }
          }
        case SyncLifecycleState.paused:
        case SyncLifecycleState.conflict:
        case SyncLifecycleState.needsAuthentication:
          break;
      }
      lastLifecycle = state.lifecycle;
    }

    if (lastPendingCount != null &&
        lastPendingCount! > 0 &&
        pendingCount == 0) {
      log.add('Queue empty', kind: SyncActivityKind.success);
    }
    lastPendingCount = pendingCount;
  }

  ref.listen(syncStateProvider, (previous, next) {
    final pending = ref.read(_pendingCountsProvider);
    next.whenData((state) => recordFromState(state, pending.queueSize));
  });

  ref.listen(_pendingCountsProvider, (previous, next) {
    final state = ref.read(syncStateProvider).value;
    if (state != null) {
      recordFromState(state, next.queueSize);
    }
  });
});

class _PendingCounts {
  const _PendingCounts({
    required this.pendingRows,
    required this.pendingCommands,
    required this.queueSize,
  });

  final int pendingRows;
  final int pendingCommands;
  final int queueSize;
}

final _pendingCountsProvider = Provider<_PendingCounts>((ref) {
  final jobs = [
    for (final job
        in ref.watch(syncOutstandingJobsProvider).value ?? const <SyncJob>[])
      if (!job.needsAttention) job,
  ];
  var rows = 0;
  var commands = 0;
  for (final job in jobs) {
    if (job.kind == SyncQueueKind.command) {
      commands++;
    } else {
      rows++;
    }
  }
  return _PendingCounts(
    pendingRows: rows,
    pendingCommands: commands,
    queueSize: jobs.length,
  );
});

final syncUiStateProvider = Provider<SyncUiSnapshot>((ref) {
  ref.watch(syncActivityWatcherProvider);

  final syncState = ref.watch(syncStateProvider).value ?? SyncState.initial;
  final pending = ref.watch(_pendingCountsProvider);
  final manualState = ref.watch(manualSyncVisualStateProvider);
  final business = ref.watch(sidebarBusinessProvider);
  final activity = ref.watch(syncActivityLogProvider);
  final lastDuration = ref.watch(_lastSyncDurationNotifierProvider);

  final issues = [
    for (final job
        in ref.watch(syncOutstandingJobsProvider).value ?? const <SyncJob>[])
      if (job.needsAttention) SyncIssue.fromJob(job),
  ];

  final metadata = ref.watch(syncMetadataStoreProvider).value;
  final identity = ref.watch(syncDeviceIdentityProvider).value;

  final cloudState = _resolveCloudState(
    syncState: syncState,
    pendingCount: pending.queueSize,
    manualState: manualState,
    issueCount: issues.length,
  );

  final currentOperation = switch (syncState.lifecycle) {
    SyncLifecycleState.syncing => _operationLabel(syncState.lastResultMessage),
    SyncLifecycleState.offline => 'Offline',
    SyncLifecycleState.failed => 'Failed',
    SyncLifecycleState.idle when pending.queueSize > 0 => 'Pending upload',
    _ => 'Idle',
  };

  return SyncUiSnapshot(
    lifecycle: syncState.lifecycle,
    connectivity: syncState.connectivity,
    pendingRows: pending.pendingRows,
    pendingCommands: pending.pendingCommands,
    queueSize: pending.queueSize,
    currentOperation: currentOperation,
    progress:
        syncState.connectivity == SyncConnectivityStatus.offline &&
            pending.queueSize > 0
        ? OfflineUiMessages.syncWhenOnline
        : syncState.lastResultMessage,
    lastSyncTime: syncState.lastSyncTime,
    lastError: syncState.errorMessage,
    lastSyncDuration: lastDuration,
    businessName: business.name,
    deviceName: identity?.deviceName() ?? 'Desktop',
    pullCursor: metadata?.pullCursor,
    recentActivity: activity,
    cloudState: cloudState,
    manualSyncState: manualState,
    isEngineRunning: syncState.isEngineRunning,
    issues: issues,
  );
});

SyncCloudVisualState _resolveCloudState({
  required SyncState syncState,
  required int pendingCount,
  required ManualSyncVisualState manualState,
  required int issueCount,
}) {
  if (syncState.connectivity == SyncConnectivityStatus.offline ||
      syncState.lifecycle == SyncLifecycleState.offline) {
    return SyncCloudVisualState.offline;
  }
  if (manualState == ManualSyncVisualState.syncing) {
    return SyncCloudVisualState.syncing;
  }
  if (issueCount > 0 ||
      syncState.lifecycle == SyncLifecycleState.failed ||
      (syncState.errorMessage?.isNotEmpty ?? false)) {
    return SyncCloudVisualState.error;
  }
  // A quiet background check keeps the "synced" icon instead of flickering.
  if (syncState.lifecycle == SyncLifecycleState.syncing &&
      (pendingCount > 0 || syncState.lastSyncTime == null)) {
    return SyncCloudVisualState.syncing;
  }
  if (pendingCount > 0) {
    return SyncCloudVisualState.pending;
  }
  return SyncCloudVisualState.synced;
}

String _operationLabel(String? message) {
  if (message == null || message.isEmpty) return 'Synchronizing…';
  final lower = message.toLowerCase();
  if (lower.startsWith('sync complete')) return 'Finishing…';
  if (lower.contains('downloading')) return 'Downloading…';
  if (lower.contains('uploading local')) return 'Uploading…';
  if (lower.contains('synchronizing')) return 'Synchronizing…';
  return message;
}

/// Retries every blocked change and syncs now.
final retryBlockedSyncProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    final storage = await ref.read(storageServiceProvider.future);
    final businessId = storage.read(StorageKeys.lastOpenedBusinessId);
    if (businessId == null || businessId.isEmpty) return;
    await ref.read(syncQueueProvider).retryAllBlocked(businessId: businessId);
    await ref.read(manualSyncVisualStateProvider.notifier).syncNow();
  };
});
