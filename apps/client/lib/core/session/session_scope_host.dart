import 'dart:async';

import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Owns the app's [ProviderContainer] and replaces it whenever the user signs
/// out, so nothing held in memory for one account is visible to the next.
///
/// Invalidating providers is not enough: Riverpod keeps the previous value
/// while an invalidated provider reloads, and keeps it for good if the reload
/// fails.
class SessionScopeHost extends StatefulWidget {
  const SessionScopeHost({
    required this.initialContainer,
    required this.createContainer,
    required this.child,
    super.key,
  });

  final ProviderContainer initialContainer;
  final Future<ProviderContainer> Function() createContainer;
  final Widget child;

  @override
  State<SessionScopeHost> createState() => _SessionScopeHostState();
}

class _SessionScopeHostState extends State<SessionScopeHost> {
  /// Null for the frame or two between two sessions.
  ProviderContainer? _container;
  ProviderSubscription<AuthStatus>? _statusSubscription;
  var _resetScheduled = false;

  @override
  void initState() {
    super.initState();
    _attach(widget.initialContainer);
  }

  void _attach(ProviderContainer container) {
    _container = container;
    _statusSubscription = container.listen(
      authProvider.select((auth) => auth.status),
      (previous, next) {
        if (next == AuthStatus.unauthenticated && _isSignedIn(previous)) {
          _scheduleReset();
        }
      },
    );
  }

  static bool _isSignedIn(AuthStatus? status) =>
      status == AuthStatus.authenticated ||
      status == AuthStatus.needsBusinessSelection ||
      status == AuthStatus.needsBusinessCreation;

  void _scheduleReset() {
    if (_resetScheduled) return;
    _resetScheduled = true;
    // After the frame, so the code that signed out finishes with its refs.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _detach())
      ..ensureVisualUpdate();
  }

  void _detach() {
    if (!mounted) return;
    final old = _container;
    _statusSubscription?.close();
    _statusSubscription = null;
    setState(() => _container = null);
    // Dispose only once the widgets reading the old container are gone.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        old?.dispose();
        LicenseMutationGate.instance.setLicensed(false);
        unawaited(_startNextSession());
      })
      ..ensureVisualUpdate();
  }

  Future<void> _startNextSession() async {
    final next = await widget.createContainer();
    if (!mounted) {
      next.dispose();
      return;
    }
    setState(() {
      _resetScheduled = false;
      _attach(next);
    });
  }

  @override
  void dispose() {
    _statusSubscription?.close();
    _container?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final container = _container;
    if (container == null) {
      return const ColoredBox(color: Color(0xFFFFFFFF));
    }
    return UncontrolledProviderScope(
      key: ObjectKey(container),
      container: container,
      child: widget.child,
    );
  }
}
