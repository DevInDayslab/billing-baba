import 'package:billing_baba/core/sync/application/sync_activity_log.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/models/sync_state.dart';

enum SyncCloudVisualState {
  synced,
  syncing,
  offline,
  pending,
  error,
}

enum ManualSyncVisualState {
  idle,
  syncing,
  completed,
  failed,
}

/// One local change the server has not accepted.
class SyncIssue {
  const SyncIssue({required this.title, required this.message});

  factory SyncIssue.fromJob(SyncJob job) {
    final name =
        job.payload['name'] ??
        job.payload['title'] ??
        job.payload['document_number'];
    final kind = job.kind == SyncQueueKind.command
        ? (job.payload['command']?.toString() ?? 'action')
        : job.entityType;
    final label = kind.replaceAll('_', ' ');
    final title =
        '${label[0].toUpperCase()}${label.substring(1)}'
        '${name == null ? '' : ' · $name'}';
    var message = job.lastError?.trim() ?? '';
    // Conflict records from older builds are raw JSON.
    if (message.isEmpty || message.startsWith('{')) {
      message = 'The server did not accept this change';
    }
    return SyncIssue(title: title, message: message);
  }

  final String title;
  final String message;
}

class SyncUiSnapshot {
  const SyncUiSnapshot({
    required this.lifecycle,
    required this.connectivity,
    required this.pendingRows,
    required this.pendingCommands,
    required this.queueSize,
    required this.currentOperation,
    required this.progress,
    required this.lastSyncTime,
    required this.lastError,
    required this.lastSyncDuration,
    required this.businessName,
    required this.deviceName,
    required this.pullCursor,
    required this.recentActivity,
    required this.cloudState,
    required this.manualSyncState,
    required this.isEngineRunning,
    this.issues = const [],
  });

  final SyncLifecycleState lifecycle;
  final SyncConnectivityStatus connectivity;
  final int pendingRows;
  final int pendingCommands;
  final int queueSize;
  final String? currentOperation;
  final String? progress;
  final DateTime? lastSyncTime;
  final String? lastError;
  final Duration? lastSyncDuration;
  final String businessName;
  final String deviceName;
  final String? pullCursor;
  final List<SyncActivityEntry> recentActivity;
  final SyncCloudVisualState cloudState;
  final ManualSyncVisualState manualSyncState;
  final bool isEngineRunning;

  /// Changes that are blocked or keep failing, for the user to act on.
  final List<SyncIssue> issues;

  bool get isOnline => connectivity == SyncConnectivityStatus.online;
  bool get isSyncing => lifecycle == SyncLifecycleState.syncing;
  bool get hasPendingWork => queueSize > 0;
  bool get hasError =>
      lifecycle == SyncLifecycleState.failed ||
      (lastError?.isNotEmpty ?? false);

  static const initial = SyncUiSnapshot(
    lifecycle: SyncLifecycleState.idle,
    connectivity: SyncConnectivityStatus.unknown,
    pendingRows: 0,
    pendingCommands: 0,
    queueSize: 0,
    currentOperation: 'Idle',
    progress: null,
    lastSyncTime: null,
    lastError: null,
    lastSyncDuration: null,
    businessName: '',
    deviceName: 'Desktop',
    pullCursor: null,
    recentActivity: [],
    cloudState: SyncCloudVisualState.synced,
    manualSyncState: ManualSyncVisualState.idle,
    isEngineRunning: false,
  );
}
