import 'dart:async';

import 'package:billing_baba/core/sync/models/sync_state.dart';

const remotePullUiRefreshDebounce = Duration(seconds: 1);

/// True when a sync pass finished and downloaded at least one row.
bool shouldRefreshAfterRemotePull({
  required SyncLifecycleState? previousLifecycle,
  required SyncState next,
}) {
  return previousLifecycle == SyncLifecycleState.syncing &&
      next.lifecycle == SyncLifecycleState.idle &&
      next.lastDownloadedCount > 0;
}

/// Coalesces pull-complete UI refreshes so a burst of idle events is one refresh.
class RemotePullUiRefreshGate {
  RemotePullUiRefreshGate({
    this.debounce = remotePullUiRefreshDebounce,
  });

  final Duration debounce;
  Timer? _timer;

  void handle({
    required SyncLifecycleState? previousLifecycle,
    required SyncState next,
    required void Function() refresh,
  }) {
    if (!shouldRefreshAfterRemotePull(
      previousLifecycle: previousLifecycle,
      next: next,
    )) {
      return;
    }
    _timer?.cancel();
    _timer = Timer(debounce, refresh);
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
