import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

/// Re-locks the app on background / desktop window hide (UI gate only).
class AppLockLifecycle extends ConsumerStatefulWidget {
  const AppLockLifecycle({
    required this.child,
    super.key,
  });

  final Widget child;

  @override
  ConsumerState<AppLockLifecycle> createState() => _AppLockLifecycleState();
}

class _AppLockLifecycleState extends ConsumerState<AppLockLifecycle>
    with WidgetsBindingObserver, WindowListener {
  var _windowHooked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (AppPlatform.current.isDesktop) {
      unawaited(_hookWindowManager());
    }
  }

  Future<void> _hookWindowManager() async {
    if (_windowHooked) return;
    try {
      await windowManager.ensureInitialized();
      windowManager.addListener(this);
      _windowHooked = true;
    } on Object {
      // Window manager may be unavailable in tests.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_windowHooked) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }

  void _lockIfNeeded() {
    ref.read(appLockProvider.notifier).lock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _lockIfNeeded();
      case AppLifecycleState.inactive:
        // On phones `inactive` also fires for system overlays (App Store
        // purchase sheet, permission prompts, Control Centre). Leaving the app
        // still reaches `hidden`, which locks.
        if (AppPlatform.current.isDesktop) _lockIfNeeded();
      case AppLifecycleState.resumed:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  void onWindowBlur() => _lockIfNeeded();

  @override
  void onWindowMinimize() => _lockIfNeeded();

  @override
  void onWindowRestore() => _lockIfNeeded();

  @override
  Widget build(BuildContext context) => widget.child;
}
