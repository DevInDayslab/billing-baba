import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// Prevents desktop embedders (notably Windows) from selecting all text when
/// a field regains focus (tab switch, widget rebuild, or window activation).
class DesktopTextSelectionGuard with WidgetsBindingObserver {
  DesktopTextSelectionGuard({
    required this.controller,
    required this.focusNode,
    this.restoreOnFocusGain = true,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// When false, focus gain does not undo a full selection (e.g. numeric fields
  /// that intentionally select all on focus).
  final bool restoreOnFocusGain;

  TextSelection? _savedSelection;
  var _restoreAfterDeactivate = false;
  var _controllerListenerAttached = false;

  static final Expando<TextSelection> _persistedSelections = Expando();
  static final Expando<bool> _userSelectAllPending = Expando();

  /// Call on Ctrl/Cmd+A key down before the embedder applies select-all.
  static void markUserSelectAll(TextEditingController controller) {
    _userSelectAllPending[controller] = true;
  }

  static bool get enabled => !kIsWeb && AppPlatform.current.isDesktop;

  /// Records the last known selection for [controller] (shared with global fix).
  static void persistSelectionFor(
    TextEditingController controller,
    TextSelection selection,
  ) {
    if (!selection.isValid) return;
    _persistedSelections[controller] = selection;
  }

  /// Assigns [text] and collapses the caret at the end (avoids select-all flash).
  static void setTextCollapsedAtEnd(
    TextEditingController controller,
    String text,
  ) {
    final selection = TextSelection.collapsed(offset: text.length);
    controller.value = TextEditingValue(text: text, selection: selection);
    persistSelectionFor(controller, selection);
    scheduleReconcileBurst(controller);
  }

  /// Runs [reconcilePlatformSelectAll] across several frames (embedder is late).
  static void scheduleReconcileBurst(
    TextEditingController controller, {
    int frames = 4,
  }) {
    if (!enabled || frames <= 0) return;
    void step(int remaining) {
      if (remaining <= 0) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        reconcilePlatformSelectAll(controller);
        step(remaining - 1);
      });
    }

    step(frames);
  }

  /// Tracks selection changes but ignores Windows spurious select-all.
  static void onControllerValueChanged(TextEditingController controller) {
    if (!enabled) return;

    final text = controller.text;
    final selection = controller.selection;
    if (!selection.isValid) return;

    final isFullSelection =
        text.isNotEmpty && selection.start == 0 && selection.end == text.length;
    if (isFullSelection && _userSelectAllPending[controller] == true) {
      _userSelectAllPending[controller] = false;
      persistSelectionFor(controller, selection);
      return;
    }
    if (!isFullSelection) {
      persistSelectionFor(controller, selection);
      return;
    }

    final previous = _persistedSelections[controller];
    final previousWasFull =
        previous != null &&
        text.isNotEmpty &&
        previous.start == 0 &&
        previous.end == text.length;
    if (previousWasFull) {
      persistSelectionFor(controller, selection);
      return;
    }

    scheduleReconcileBurst(controller, frames: 2);
  }

  /// Undoes embedder select-all when the user did not intentionally select all.
  static void reconcilePlatformSelectAll(
    TextEditingController controller, {
    TextSelection? savedOverride,
  }) {
    if (!enabled) return;

    final text = controller.text;
    if (text.isEmpty) return;

    final current = controller.selection;
    if (!current.isValid) return;

    final isFullSelection = current.start == 0 && current.end == text.length;
    if (!isFullSelection) return;

    final saved = savedOverride ?? _persistedSelections[controller];
    if (saved == null) {
      final collapsed = TextSelection.collapsed(offset: text.length);
      controller.selection = collapsed;
      persistSelectionFor(controller, collapsed);
      return;
    }

    final savedWasFull =
        saved.start == 0 && saved.end == text.length && text.isNotEmpty;
    if (savedWasFull) return;

    controller.selection = saved;
    persistSelectionFor(controller, saved);
  }

  void attach() {
    if (!enabled) return;
    WidgetsBinding.instance.addObserver(this);
    focusNode.addListener(_onFocusChange);
    if (!_controllerListenerAttached) {
      controller.addListener(_onControllerChanged);
      _controllerListenerAttached = true;
    }
    _DesktopWindowFocusBridge.instance.register(this);
  }

  void dispose() {
    if (!enabled) return;
    _persistSelection(controller.selection);
    _DesktopWindowFocusBridge.instance.unregister(this);
    focusNode.removeListener(_onFocusChange);
    if (_controllerListenerAttached) {
      controller.removeListener(_onControllerChanged);
      _controllerListenerAttached = false;
    }
    WidgetsBinding.instance.removeObserver(this);
  }

  void _onControllerChanged() {
    if (!focusNode.hasFocus) return;
    onControllerValueChanged(controller);
    _savedSelection = controller.selection;
  }

  void _onFocusChange() {
    if (!focusNode.hasFocus) {
      _savedSelection = controller.selection;
      _persistSelection(controller.selection);
      return;
    }
    if (restoreOnFocusGain) {
      _scheduleRestoreIfNeeded();
    }
  }

  void markWindowDeactivated() {
    if (!focusNode.hasFocus) return;
    _savedSelection = controller.selection;
    _persistSelection(controller.selection);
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

  void _persistSelection(TextSelection selection) {
    persistSelectionFor(controller, selection);
  }

  TextSelection? _selectionToRestore() {
    final saved = _savedSelection;
    if (saved != null && saved.isValid) return saved;
    final persisted = _persistedSelections[controller];
    if (persisted != null && persisted.isValid) return persisted;
    return null;
  }

  void _restoreIfPlatformSelectedAll() {
    reconcilePlatformSelectAll(
      controller,
      savedOverride: _selectionToRestore(),
    );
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
