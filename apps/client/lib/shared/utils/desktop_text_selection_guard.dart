import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// Prevents desktop embedders (notably Windows) from selecting all text when
/// the app window regains focus while a field stays focused.
class DesktopTextSelectionGuard with WidgetsBindingObserver {
  DesktopTextSelectionGuard({
    required this.controller,
    required this.focusNode,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  TextSelection? _savedSelection;
  var _restoreAfterDeactivate = false;

  static bool get enabled => !kIsWeb && AppPlatform.current.isDesktop;

  void attach() {
    if (!enabled) return;
    WidgetsBinding.instance.addObserver(this);
    focusNode.addListener(_onFocusChange);
    _DesktopWindowFocusBridge.instance.register(this);
  }

  void dispose() {
    if (!enabled) return;
    _DesktopWindowFocusBridge.instance.unregister(this);
    focusNode.removeListener(_onFocusChange);
    WidgetsBinding.instance.removeObserver(this);
  }

  void _onFocusChange() {
    if (!focusNode.hasFocus) {
      _savedSelection = controller.selection;
    }
  }

  void markWindowDeactivated() {
    if (!focusNode.hasFocus) return;
    _savedSelection = controller.selection;
    _restoreAfterDeactivate = true;
  }

  void markWindowActivated() {
    if (!_restoreAfterDeactivate) return;
    _restoreAfterDeactivate = false;
    _scheduleRestoreIfNeeded();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        markWindowDeactivated();
      case AppLifecycleState.resumed:
        markWindowActivated();
      case AppLifecycleState.detached:
        break;
    }
  }

  void _scheduleRestoreIfNeeded() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!focusNode.hasFocus) return;
      _restoreIfPlatformSelectedAll();
    });
  }

  void _restoreIfPlatformSelectedAll() {
    final saved = _savedSelection;
    if (saved == null || !saved.isValid) return;

    final text = controller.text;
    if (text.isEmpty) return;

    final current = controller.selection;
    if (!current.isValid) return;

    final isFullSelection = current.start == 0 && current.end == text.length;
    if (!isFullSelection) return;

    final savedWasFull =
        saved.start == 0 && saved.end == text.length && text.isNotEmpty;
    if (savedWasFull) return;

    controller.selection = saved;
  }
}

/// Routes native window blur/focus to active [DesktopTextSelectionGuard]s.
class _DesktopWindowFocusBridge with WindowListener {
  _DesktopWindowFocusBridge._();

  static final _DesktopWindowFocusBridge instance =
      _DesktopWindowFocusBridge._();

  final Set<DesktopTextSelectionGuard> _guards = {};
  var _listening = false;

  void register(DesktopTextSelectionGuard guard) {
    _guards.add(guard);
    unawaited(_ensureListening());
  }

  void unregister(DesktopTextSelectionGuard guard) {
    _guards.remove(guard);
  }

  Future<void> _ensureListening() async {
    if (_listening || !DesktopTextSelectionGuard.enabled) return;
    try {
      await windowManager.ensureInitialized();
      windowManager.addListener(this);
      _listening = true;
    } on Object catch (error, stackTrace) {
      debugPrint('DesktopWindowFocusBridge: $error\n$stackTrace');
    }
  }

  @override
  void onWindowBlur() {
    for (final guard in _guards) {
      guard.markWindowDeactivated();
    }
  }

  @override
  void onWindowFocus() {
    for (final guard in _guards) {
      guard.markWindowActivated();
    }
  }
}
