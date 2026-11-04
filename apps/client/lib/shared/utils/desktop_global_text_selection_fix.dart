import 'package:billing_baba/shared/utils/desktop_text_selection_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// App-wide desktop fix for Windows embedder "select all on focus" and
/// misaligned selection highlights on single-line fields.
class DesktopGlobalTextSelectionFix extends StatefulWidget {
  const DesktopGlobalTextSelectionFix({required this.child, super.key});

  final Widget child;

  @override
  State<DesktopGlobalTextSelectionFix> createState() =>
      _DesktopGlobalTextSelectionFixState();
}

class _DesktopGlobalTextSelectionFixState
    extends State<DesktopGlobalTextSelectionFix> {
  TextEditingController? _trackedController;
  VoidCallback? _controllerListener;

  bool _onKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.keyA) return false;
    final keyboard = HardwareKeyboard.instance;
    if (!keyboard.isControlPressed && !keyboard.isMetaPressed) {
      return false;
    }

    final controller = _focusedEditableTextState()?.widget.controller;
    if (controller != null) {
      DesktopTextSelectionGuard.markUserSelectAll(controller);
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    if (DesktopTextSelectionGuard.enabled) {
      FocusManager.instance.addListener(_onFocusChanged);
      HardwareKeyboard.instance.addHandler(_onKeyEvent);
    }
  }

  @override
  void dispose() {
    if (DesktopTextSelectionGuard.enabled) {
      FocusManager.instance.removeListener(_onFocusChanged);
      HardwareKeyboard.instance.removeHandler(_onKeyEvent);
    }
    _detachControllerListener();
    super.dispose();
  }

  void _onFocusChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncTrackedController();
      _reconcileFocusedField();
    });
  }

  void _syncTrackedController() {
    final state = _focusedEditableTextState();
    final controller = state?.widget.controller;
    if (controller == null) {
      _detachControllerListener();
      return;
    }
    if (identical(controller, _trackedController)) return;
    _detachControllerListener();
    _trackedController = controller;
    _controllerListener = () {
      DesktopTextSelectionGuard.onControllerValueChanged(controller);
    };
    controller.addListener(_controllerListener!);
    DesktopTextSelectionGuard.persistSelectionFor(
      controller,
      controller.selection,
    );
  }

  void _detachControllerListener() {
    if (_trackedController != null && _controllerListener != null) {
      _trackedController!.removeListener(_controllerListener!);
    }
    _trackedController = null;
    _controllerListener = null;
  }

  void _reconcileFocusedField() {
    final state = _focusedEditableTextState();
    final controller = state?.widget.controller;
    if (controller == null) return;
    DesktopTextSelectionGuard.reconcilePlatformSelectAll(controller);
  }

  EditableTextState? _focusedEditableTextState() {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null || !context.mounted) return null;

    final ancestor = context.findAncestorStateOfType<EditableTextState>();
    if (ancestor != null) return ancestor;

    EditableTextState? found;
    void visit(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is EditableTextState) {
        found = element.state as EditableTextState;
        return;
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Sets [controller] text after a list/dialog pick — no focus, no select-all.
void applyPickedValueToField(
  TextEditingController controller,
  String text, {
  BuildContext? context,
}) {
  if (context != null) {
    FocusScope.of(context).unfocus();
  } else {
    FocusManager.instance.primaryFocus?.unfocus();
  }
  DesktopTextSelectionGuard.setTextCollapsedAtEnd(controller, text);
}

void setTextEditingValueCollapsedAtEnd(
  TextEditingController controller,
  String text,
) {
  applyPickedValueToField(controller, text);
}
