import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shows a confirmation dialog before closing an unsaved form.
///
/// Returns `true` if the user confirms they want to discard changes.
Future<bool> showCloseFormDialog(
  BuildContext context, {
  required String title,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => _CloseFormDialog(title: title),
  );
  return confirmed ?? false;
}

class _CloseFormDialog extends StatefulWidget {
  const _CloseFormDialog({required this.title});

  final String title;

  @override
  State<_CloseFormDialog> createState() => _CloseFormDialogState();
}

class _CloseFormDialogState extends State<_CloseFormDialog> {
  final _cancelFocus = FocusNode();
  final _okFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _okFocus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _cancelFocus.dispose();
    _okFocus.dispose();
    super.dispose();
  }

  void _confirm() => Navigator.of(context).pop(true);

  void _cancel() => Navigator.of(context).pop(false);

  void _activateFocusedAction() {
    if (_cancelFocus.hasFocus) {
      _cancel();
    } else {
      _confirm();
    }
  }

  void _focusCancel() => _cancelFocus.requestFocus();

  void _focusOk() => _okFocus.requestFocus();

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): _focusCancel,
        const SingleActivator(LogicalKeyboardKey.arrowRight): _focusOk,
        const SingleActivator(LogicalKeyboardKey.enter): _activateFocusedAction,
        const SingleActivator(LogicalKeyboardKey.numpadEnter):
            _activateFocusedAction,
      },
      child: AlertDialog(
        title: Text(widget.title),
        content: const Text(
          'You will lose any unsaved changes. Do you want to continue?',
        ),
        actions: [
          TextButton(
            focusNode: _cancelFocus,
            onPressed: _cancel,
            child: const Text('Cancel'),
          ),
          FilledButton(
            focusNode: _okFocus,
            autofocus: true,
            onPressed: _confirm,
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}
