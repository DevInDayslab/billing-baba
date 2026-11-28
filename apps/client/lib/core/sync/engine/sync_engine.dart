import 'dart:async';
import 'dart:math' as math;

import 'package:billing_baba/core/logging/logging_service.dart';
import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/sync/engine/connectivity_monitor.dart';
import 'package:billing_baba/core/sync/engine/sync_coordinator.dart';
import 'package:billing_baba/core/sync/engine/sync_scheduler.dart';
import 'package:billing_baba/core/sync/models/sync_result.dart';
import 'package:billing_baba/core/sync/models/sync_state.dart';
import 'package:flutter/widgets.dart';

/// Minimum gap between a finished pass and the next periodic one.
const Duration kMinAutoSyncGap = Duration(seconds: 10);

/// Longest pause between periodic passes while they keep failing.
const Duration kMaxFailureBackoff = Duration(minutes: 2);

/// Wait after a local change so the rows of one save upload together.
const Duration kLocalChangeDebounce = Duration(milliseconds: 800);

/// Owns the offline sync runtime lifecycle and triggers.
///
/// Orchestration lives in [SyncCoordinator]. Triggers: app startup, local
/// changes, connectivity restored, app resume, manual refresh and a periodic
/// timer.
class SyncEngine {
  SyncEngine({
    required ConnectivityMonitor connectivityMonitor,
    required this._scheduler,
    required this._coordinator,
    this._localChanges,
    this.localChangeDebounce = kLocalChangeDebounce,
  }) : _connectivity = connectivityMonitor;

  final ConnectivityMonitor _connectivity;
  final SyncScheduler _scheduler;
  final SyncCoordinator _coordinator;

  /// Mutation ids waiting to upload; a new id means the user changed data.
  final Stream<Set<String>> Function()? _localChanges;
  final Duration localChangeDebounce;

  final _stateController = StreamController<SyncState>.broadcast();
  SyncState _state = SyncState.initial;

  StreamSubscription<SyncConnectivityStatus>? _connectivitySub;
  StreamSubscription<Set<String>>? _localSub;
  Timer? _localTimer;
  final _seenChanges = <String>{};
  bool _initialized = false;
  bool _running = false;
  bool _autoSyncEnabled = false;
  Future<SyncResult>? _inFlight;
  bool _rerunRequested = false;
  DateTime? _lastPassFinishedAt;
  int _consecutiveFailures = 0;

  SyncState get state => _state;
  Stream<SyncState> get stateChanges => _stateController.stream;
  bool get isRunning => _running;
  bool get isInitialized => _initialized;
  SyncCoordinator get coordinator => _coordinator;

  /// Initializes monitors/scheduler. Does **not** run sync.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    _scheduler.setCallback(_onScheduleTrigger);
    await _connectivity.start();
    _connectivitySub = _connectivity.onStatusChanged.listen(_onConnectivity);

    final status = await _connectivity.checkNow();
    _applyConnectivity(status, emitSchedule: false);

    _emit(
      _state.copyWith(
        isEngineRunning: false,
        lifecycle: status == SyncConnectivityStatus.offline
            ? SyncLifecycleState.offline
            : SyncLifecycleState.idle,
        clearError: true,
      ),
    );

    LoggingService.instance.info(
      'SyncEngine initialized (autoSync=$_autoSyncEnabled)',
    );
  }

  /// Starts scheduler + connectivity handling.
  Future<void> start({bool enableAutoSync = true}) async {
    await initialize();
    if (_running) return;
    _running = true;
    _autoSyncEnabled = enableAutoSync;
    _scheduler.start();
    if (enableAutoSync) {
      _localSub = _localChanges?.call().listen(_onLocalChanges);
    }
    _emit(_state.copyWith(isEngineRunning: true));
    LoggingService.instance.info(
      'SyncEngine started (autoSync=$_autoSyncEnabled)',
    );
  }

  Future<void> stop() async {
    _scheduler.stop();
    _running = false;
    _localTimer?.cancel();
    await _localSub?.cancel();
    _localSub = null;
    _seenChanges.clear();
    _emit(
      _state.copyWith(
        isEngineRunning: false,
        lifecycle: SyncLifecycleState.paused,
        clearNextScheduled: true,
      ),
    );
    LoggingService.instance.info('SyncEngine stopped');
  }

  /// Manual sync request.
  void schedule([
    SyncScheduleTrigger trigger = SyncScheduleTrigger.manualRefresh,
  ]) {
    _emit(
      _state.copyWith(nextScheduledSync: _scheduler.nextScheduledSync),
    );
    if (_autoSyncEnabled || trigger == SyncScheduleTrigger.manualRefresh) {
      unawaited(syncNow());
    }
  }

  /// Syncs and completes when everything requested so far has been handled.
  ///
  /// A call during a running pass queues one more pass and shares its result,
  /// so a change saved mid-pass is not left for the next timer tick.
  Future<SyncResult> syncNow() {
    final running = _inFlight;
    if (running != null) {
      _rerunRequested = true;
      return running;
    }
    return _inFlight = _runPasses().whenComplete(() => _inFlight = null);
  }

  Future<SyncResult> _runPasses() async {
    await initialize();
    while (true) {
      _rerunRequested = false;
      if (_state.connectivity == SyncConnectivityStatus.offline) {
        // The platform can miss the "back online" event.
        final status = await _connectivity.checkNow();
        _applyConnectivity(status, emitSchedule: false);
      }
      final result = await _coordinator.orchestrate(
        currentState: _state,
        emit: (update) => _emit(update(_state)),
      );
      _lastPassFinishedAt = DateTime.now();
      _consecutiveFailures = result.success ? 0 : _consecutiveFailures + 1;
      // Failing passes wait for the timer's backoff instead of looping.
      if (!_rerunRequested || !result.success) return result;
    }
  }

  Future<void> dispose() async {
    await stop();
    await _connectivitySub?.cancel();
    await _connectivity.dispose();
    _scheduler.dispose();
    _coordinator.dispose();
    await _stateController.close();
  }

  void _onLocalChanges(Set<String> pending) {
    final fresh = pending.difference(_seenChanges);
    _seenChanges.addAll(pending);
    if (fresh.isEmpty || !_autoSyncEnabled) return;
    _localTimer?.cancel();
    _localTimer = Timer(localChangeDebounce, () {
      if (_state.connectivity == SyncConnectivityStatus.offline) return;
      unawaited(syncNow());
    });
  }

  void _onScheduleTrigger(SyncScheduleTrigger trigger) {
    _emit(
      _state.copyWith(nextScheduledSync: _scheduler.nextScheduledSync),
    );
    if (!_autoSyncEnabled) return;
    if (_state.connectivity == SyncConnectivityStatus.offline) return;
    if (!_isAppForeground) return;

    // Opening the app, coming back online or asking to refresh syncs at once.
    if (trigger == SyncScheduleTrigger.periodicTimer) {
      if (_inFlight != null) return;
      final last = _lastPassFinishedAt;
      if (last != null && DateTime.now().difference(last) < _periodicGap()) {
        return;
      }
    }
    unawaited(syncNow());
  }

  Duration _periodicGap() {
    if (_consecutiveFailures == 0) return kMinAutoSyncGap;
    final seconds =
        _scheduler.periodicInterval.inSeconds *
        math.pow(2, math.min(_consecutiveFailures, 6)).toInt();
    return Duration(
      seconds: math.min(seconds, kMaxFailureBackoff.inSeconds),
    );
  }

  /// Desktop windows report `inactive`/`hidden` when unfocused or minimised but
  /// keep running, so a shop counter must keep receiving changes then.
  bool get _isAppForeground {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) return true;
    if (state == AppLifecycleState.detached) return false;
    return AppPlatform.current.isDesktop || state == AppLifecycleState.inactive;
  }

  void _onConnectivity(SyncConnectivityStatus status) {
    _applyConnectivity(status, emitSchedule: true);
  }

  void _applyConnectivity(
    SyncConnectivityStatus status, {
    required bool emitSchedule,
  }) {
    final lifecycle = status == SyncConnectivityStatus.offline
        ? SyncLifecycleState.offline
        : (_state.lifecycle == SyncLifecycleState.offline
              ? SyncLifecycleState.idle
              : _state.lifecycle);

    _emit(
      _state.copyWith(
        connectivity: status,
        lifecycle: lifecycle,
        clearError:
            _state.lifecycle == SyncLifecycleState.offline &&
            status == SyncConnectivityStatus.online,
      ),
    );
    if (emitSchedule) {
      _consecutiveFailures = 0;
      _scheduler.onConnectivityChanged(status);
    }
  }

  void _emit(SyncState next) {
    _state = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }
}
