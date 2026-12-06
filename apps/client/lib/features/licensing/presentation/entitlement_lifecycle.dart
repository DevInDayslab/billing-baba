import 'dart:async';

import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/providers/connectivity_provider.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/subscription/application/apple/apple_iap_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps the plan in sync with the backend on every platform: refreshes the
/// shared entitlement when the app returns to the foreground (so a purchase or
/// renewal made on another device shows up), and on iOS keeps the StoreKit
/// transaction listener running while signed in.
class EntitlementLifecycle extends ConsumerStatefulWidget {
  const EntitlementLifecycle({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<EntitlementLifecycle> createState() =>
      _EntitlementLifecycleState();
}

class _EntitlementLifecycleState extends ConsumerState<EntitlementLifecycle>
    with WidgetsBindingObserver {
  static const _minRefreshGap = Duration(seconds: 20);

  /// How often the offline licence is re-checked against the clock while the
  /// app is open (plan end time, days offline, clock moved back).
  static const _licenceCheckInterval = Duration(minutes: 1);
  DateTime? _lastRefresh;
  Timer? _licenceTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _licenceTimer = Timer.periodic(_licenceCheckInterval, (_) {
      if (!mounted) return;
      if (ref.read(authProvider).session == null) return;
      unawaited(ref.read(accountEntitlementsProvider.notifier).reevaluate());
    });
  }

  @override
  void dispose() {
    _licenceTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final signedIn = ref.read(authProvider).session != null;
    if (!signedIn) return;
    final now = DateTime.now();
    final last = _lastRefresh;
    if (last != null && now.difference(last) < _minRefreshGap) return;
    _lastRefresh = now;
    // Failures keep the last verified entitlement (see refresh()).
    unawaited(ref.read(accountEntitlementsProvider.notifier).refresh());
    // Retry any purchase that could not be activated earlier (e.g. offline).
    if (AppConfig.useAppleBilling) {
      unawaited(ref.read(appleIapServiceProvider).syncPending());
    }
  }

  @override
  Widget build(BuildContext context) {
    // Back online: confirm the licence at once (lifts offline read-only).
    // Connection lost: stop relying on the last server answer.
    ref.listen<bool>(networkConnectivityProvider, (previous, connected) {
      if (ref.read(authProvider).session == null) return;
      final entitlements = ref.read(accountEntitlementsProvider.notifier);
      if (previous == false && connected) {
        unawaited(entitlements.refresh());
      } else if (previous == true && !connected) {
        entitlements.connectivityLost();
        unawaited(entitlements.reevaluate());
      }
    });
    if (ref.watch(authProvider.select((s) => s.session != null))) {
      ref.watch(appleIapBootstrapProvider);
    }
    return widget.child;
  }
}
