import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Native runners call `deviceSlept` here when the device sleeps or its screen
/// is locked.
const appLockDeviceChannel = MethodChannel('billing_baba/device_lock');

/// How long the app may go unused before it locks.
const appLockIdleTimeout = Duration(minutes: 30);

const _checkInterval = Duration(seconds: 15);

/// A silence this long between checks means the computer was suspended.
const _suspendGap = Duration(minutes: 2);

/// Re-locks the app after [appLockIdleTimeout] without input, and when the
/// device sleeps (UI gate only).
///
/// Minimising the window or switching to another app does not lock.
class AppLockLifecycle extends ConsumerStatefulWidget {
  const AppLockLifecycle({
    required this.child,
    this.now = DateTime.now,
    this.platform,
    super.key,
  });

  final Widget child;

  /// Wall clock, which keeps counting while the app or device is suspended.
  final DateTime Function() now;

  /// Defaults to the platform the app runs on.
  final AppPlatform? platform;

  @override
  ConsumerState<AppLockLifecycle> createState() => _AppLockLifecycleState();
}

class _AppLockLifecycleState extends ConsumerState<AppLockLifecycle>
    with WidgetsBindingObserver {
  late DateTime _lastInput;
  late DateTime _lastCheck;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _lastInput = _lastCheck = widget.now();
    WidgetsBinding.instance.addObserver(this);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    HardwareKeyboard.instance.addHandler(_onKey);
    appLockDeviceChannel.setMethodCallHandler(_onDeviceCall);
    _ticker = Timer.periodic(_checkInterval, (_) => _check());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    appLockDeviceChannel.setMethodCallHandler(null);
    HardwareKeyboard.instance.removeHandler(_onKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _lock() => ref.read(appLockProvider.notifier).lock();

  void _check() {
    final now = widget.now();
    // Only Windows needs this: with Modern Standby it may not report sleep.
    // Phones and macOS pause background apps, so a gap there proves nothing.
    final wasSuspended =
        (widget.platform ?? AppPlatform.current).isWindows &&
        now.difference(_lastCheck) >= _suspendGap;
    _lastCheck = now;
    if (wasSuspended || now.difference(_lastInput) >= appLockIdleTimeout) {
      _lock();
    }
  }

  void _onInput() {
    // Check first: the first touch after a long break must not count as use.
    _check();
    _lastInput = _lastCheck;
  }

  void _onPointer(PointerEvent event) => _onInput();

  bool _onKey(KeyEvent event) {
    _onInput();
    return false;
  }

  Future<void> _onDeviceCall(MethodCall call) async {
    if (call.method == 'deviceSlept') _lock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Timers may not have run while the app was in the background.
    if (state == AppLifecycleState.resumed) _check();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
