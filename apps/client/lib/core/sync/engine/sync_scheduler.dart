import 'dart:async';

import 'package:billing_baba/core/logging/logging_service.dart';
import 'package:billing_baba/core/sync/engine/sync_pause_gate.dart';
import 'package:billing_baba/core/sync/models/sync_state.dart';
import 'package:flutter/widgets.dart';

typedef SyncScheduleCallback = void Function(SyncScheduleTrigger trigger);

/// Default interval when a test or caller does not specify one.
const Duration kDefaultSyncInterval = Duration(minutes: 5);

/// Foreground poll so another device's sale/purchase appears without hot reload.
const Duration kForegroundSyncInterval = Duration(seconds: 60);

enum SyncScheduleTrigger {
  appStartup,
  connectivityRestored,
  manualRefresh,
  periodicTimer,
  applicationResume,
}

/// Schedules sync triggers without executing sync work.
class SyncScheduler with WidgetsBindingObserver {
  SyncScheduler({
    this.periodicInterval = kDefaultSyncInterval,
    this._onTrigger,
  });

  final Duration periodicInterval;
  SyncScheduleCallback? _onTrigger;

  Timer? _periodic;
  bool _started = false;
  SyncConnectivityStatus _lastConnectivity = SyncConnectivityStatus.unknown;
  DateTime? _nextScheduledSync;

  bool get isStarted => _started;
  DateTime? get nextScheduledSync => _nextScheduledSync;

  void setCallback(SyncScheduleCallback callback) {
    _onTrigger = callback;
  }

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _armPeriodic();
    LoggingService.instance.info('SyncScheduler started');
    _emit(SyncScheduleTrigger.appStartup);
  }

  void stop() {
    if (!_started) return;
    _started = false;
    WidgetsBinding.instance.removeObserver(this);
    _periodic?.cancel();
    _periodic = null;
    _nextScheduledSync = null;
    LoggingService.instance.info('SyncScheduler stopped');
  }

  void requestManualRefresh() {
    _emit(SyncScheduleTrigger.manualRefresh);
  }

  void onConnectivityChanged(SyncConnectivityStatus status) {
    final wasOffline =
        _lastConnectivity == SyncConnectivityStatus.offline ||
        _lastConnectivity == SyncConnectivityStatus.unknown;
    _lastConnectivity = status;
    if (status == SyncConnectivityStatus.online && wasOffline) {
      _emit(SyncScheduleTrigger.connectivityRestored);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        SyncPauseGate.instance.invalidateInFlightForAppLifecycle();
      case AppLifecycleState.resumed:
        _emit(SyncScheduleTrigger.applicationResume);
      case AppLifecycleState.detached:
        break;
    }
  }

  void _armPeriodic() {
    _periodic?.cancel();
    _nextScheduledSync = DateTime.now().toUtc().add(periodicInterval);
    _periodic = Timer.periodic(periodicInterval, (_) {
      _nextScheduledSync = DateTime.now().toUtc().add(periodicInterval);
      _emit(SyncScheduleTrigger.periodicTimer);
    });
  }

  void _emit(SyncScheduleTrigger trigger) {
    LoggingService.instance.info('SyncScheduler trigger: $trigger');
    _onTrigger?.call(trigger);
  }

  void dispose() {
    stop();
  }
}
