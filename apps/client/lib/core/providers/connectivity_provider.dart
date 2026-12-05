import 'dart:async';

import 'package:billing_baba/core/services/connectivity_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the device currently has network connectivity.
final networkConnectivityProvider =
    NotifierProvider<NetworkConnectivityNotifier, bool>(
      NetworkConnectivityNotifier.new,
    );

class NetworkConnectivityNotifier extends Notifier<bool> {
  StreamSubscription<List<ConnectivityResult>>? _subscription;

  @override
  bool build() {
    final service = ConnectivityService();
    ref.onDispose(() => unawaited(_subscription?.cancel()));

    _subscription = service.onConnectivityChanged.listen((results) {
      if (_isConnected(results)) {
        _stopChecking();
        state = true;
        return;
      }
      // The system says "none": believe it only if the API host is also
      // unreachable, and keep checking so the app comes back on its own.
      unawaited(_confirmOffline());
    });
    ref.onDispose(_stopChecking);

    unawaited(
      service.isConnected.then((connected) {
        if (ref.mounted) state = connected;
      }),
    );

    return true;
  }

  Timer? _recheck;

  Future<void> _confirmOffline() async {
    final reachable = await ConnectivityService.canReachApi();
    if (!ref.mounted) return;
    state = reachable;
    if (reachable) {
      _stopChecking();
    } else {
      _recheck ??= Timer.periodic(const Duration(seconds: 10), (_) async {
        final back = await ConnectivityService().isConnected;
        if (!ref.mounted || !back) return;
        _stopChecking();
        state = true;
      });
    }
  }

  void _stopChecking() {
    _recheck?.cancel();
    _recheck = null;
  }

  bool _isConnected(List<ConnectivityResult> results) {
    return !results.contains(ConnectivityResult.none);
  }
}
