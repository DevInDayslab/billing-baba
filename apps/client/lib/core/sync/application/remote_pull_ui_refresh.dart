import 'dart:async';

import 'package:billing_baba/core/sync/models/sync_state.dart';

const remotePullUiRefreshDebounce = Duration(milliseconds: 400);

/// True when a sync pass finished and wrote at least one remote row.
bool shouldRefreshAfterRemotePull({
  required SyncLifecycleState? previousLifecycle,
  required SyncState next,
}) {
  return previousLifecycle == SyncLifecycleState.syncing &&
      next.lifecycle == SyncLifecycleState.idle &&
      next.lastDownloadedCount > 0;
}

/// Coalesces pull-complete UI refreshes so a burst of idle events is one
/// refresh covering every changed entity type.
class RemotePullUiRefreshGate {
  RemotePullUiRefreshGate({
    this.debounce = remotePullUiRefreshDebounce,
  });

  final Duration debounce;
  Timer? _timer;
  final _changed = <String>{};
  int _seenRevision = 0;

  void handle({
    required SyncLifecycleState? previousLifecycle,
    required SyncState next,
    required void Function(Set<String> changedEntities) refresh,
  }) {
    final newData = next.dataRevision != _seenRevision;
    if (!newData &&
        !shouldRefreshAfterRemotePull(
          previousLifecycle: previousLifecycle,
          next: next,
        )) {
      return;
    }
    _seenRevision = next.dataRevision;
    _changed.addAll(next.changedEntities);
    _timer?.cancel();
    _timer = Timer(debounce, () {
      final changed = Set<String>.of(_changed);
      _changed.clear();
      refresh(changed);
    });
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    _changed.clear();
  }
}
