/// Coarse connectivity for the sync runtime.
enum SyncConnectivityStatus {
  online,
  offline,
  unknown,
}

/// High-level lifecycle state of the offline sync runtime.
enum SyncLifecycleState {
  idle,
  offline,
  syncing,
  paused,
  failed,
  conflict,
  needsAuthentication,
}

/// Immutable snapshot of sync runtime status.
class SyncState {
  const SyncState({
    this.lifecycle = SyncLifecycleState.idle,
    this.connectivity = SyncConnectivityStatus.unknown,
    this.isEngineRunning = false,
    this.lastSyncTime,
    this.nextScheduledSync,
    this.pendingJobs = 0,
    this.runningJobId,
    this.errorMessage,
    this.lastResultMessage,
    this.lastDownloadedCount = 0,
    this.attentionCount = 0,
    this.dataRevision = 0,
    this.changedEntities = const {},
  });

  final SyncLifecycleState lifecycle;
  final SyncConnectivityStatus connectivity;
  final bool isEngineRunning;
  final DateTime? lastSyncTime;
  final DateTime? nextScheduledSync;
  final int pendingJobs;
  final String? runningJobId;
  final String? errorMessage;
  final String? lastResultMessage;
  final int lastDownloadedCount;

  /// Local changes that are blocked or keep failing.
  final int attentionCount;

  /// Bumped when a pass wrote remote data into the local database.
  final int dataRevision;

  /// Entity types written by the pass that produced [dataRevision].
  final Set<String> changedEntities;

  static const initial = SyncState();

  bool get isOnline => connectivity == SyncConnectivityStatus.online;

  SyncState copyWith({
    SyncLifecycleState? lifecycle,
    SyncConnectivityStatus? connectivity,
    bool? isEngineRunning,
    DateTime? lastSyncTime,
    DateTime? nextScheduledSync,
    int? pendingJobs,
    String? runningJobId,
    String? errorMessage,
    String? lastResultMessage,
    int? lastDownloadedCount,
    int? attentionCount,
    int? dataRevision,
    Set<String>? changedEntities,
    bool clearRunningJob = false,
    bool clearError = false,
    bool clearNextScheduled = false,
  }) {
    return SyncState(
      lifecycle: lifecycle ?? this.lifecycle,
      connectivity: connectivity ?? this.connectivity,
      isEngineRunning: isEngineRunning ?? this.isEngineRunning,
      lastSyncTime: lastSyncTime ?? this.lastSyncTime,
      nextScheduledSync: clearNextScheduled
          ? null
          : (nextScheduledSync ?? this.nextScheduledSync),
      pendingJobs: pendingJobs ?? this.pendingJobs,
      runningJobId: clearRunningJob
          ? null
          : (runningJobId ?? this.runningJobId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastResultMessage: lastResultMessage ?? this.lastResultMessage,
      lastDownloadedCount: lastDownloadedCount ?? this.lastDownloadedCount,
      attentionCount: attentionCount ?? this.attentionCount,
      dataRevision: dataRevision ?? this.dataRevision,
      changedEntities: changedEntities ?? this.changedEntities,
    );
  }
}
