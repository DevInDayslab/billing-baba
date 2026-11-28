import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// True when the focused field has a non-empty text selection (use normal copy/paste).
bool shouldSuppressPosCartClipboardShortcuts() {
  final focus = FocusManager.instance.primaryFocus;
  if (focus == null) return false;

  final context = focus.context;
  if (context == null) return false;

  final editable = context.findAncestorStateOfType<EditableTextState>();
  if (editable == null) return false;

  final selection = editable.textEditingValue.selection;
  if (!selection.isValid || selection.isCollapsed) {
    return false;
  }
  return true;
}

bool _isModifierHeld(KeyDownEvent event) {
  final useMeta = AppPlatform.current.isMacOS;
  return useMeta
      ? HardwareKeyboard.instance.isMetaPressed
      : HardwareKeyboard.instance.isControlPressed;
}

bool isPosCartClipboardCopyKey(KeyDownEvent event) {
  if (!_isModifierHeld(event)) return false;
  return event.logicalKey == LogicalKeyboardKey.keyC;
}

bool isPosCartClipboardPasteKey(KeyDownEvent event) {
  if (!_isModifierHeld(event)) return false;
  return event.logicalKey == LogicalKeyboardKey.keyV;
}

/// Returns true when the event was handled (cart copy/paste).
bool handlePosCartClipboardKeyEvent(
  KeyEvent event, {
  required VoidCallback onCopyBillItems,
  required VoidCallback onPasteBillItems,
}) {
  if (event is! KeyDownEvent) return false;
  if (shouldSuppressPosCartClipboardShortcuts()) return false;

  if (isPosCartClipboardCopyKey(event)) {
    onCopyBillItems();
    return true;
  }
  if (isPosCartClipboardPasteKey(event)) {
    onPasteBillItems();
    return true;
  }
  return false;
}

Map<ShortcutActivator, VoidCallback> buildPosCartClipboardShortcutBindings({
  required VoidCallback onCopyBillItems,
  required VoidCallback onPasteBillItems,
}) {
  final useMeta = AppPlatform.current.isMacOS;
  void guarded(VoidCallback action) {
    if (shouldSuppressPosCartClipboardShortcuts()) return;
    action();
  }

  return {
    SingleActivator(
      LogicalKeyboardKey.keyC,
      control: !useMeta,
      meta: useMeta,
    ): () =>
        guarded(onCopyBillItems),
    SingleActivator(
      LogicalKeyboardKey.keyV,
      control: !useMeta,
      meta: useMeta,
    ): () =>
        guarded(onPasteBillItems),
  };
}
