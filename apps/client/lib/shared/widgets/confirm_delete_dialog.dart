import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shared "Delete …?" confirmation used across Items, Services and Parties.
///
/// Keyboard: Enter confirms, Esc cancels, Left/Right (or Tab) switch between
/// the two buttons.
Future<bool> showConfirmDeleteDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _ConfirmDeleteDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
    ),
  );
  return result ?? false;
}

class _ConfirmDeleteDialog extends StatefulWidget {
  const _ConfirmDeleteDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
  });

  final String title;
  final String message;
  final String confirmLabel;

  @override
  State<_ConfirmDeleteDialog> createState() => _ConfirmDeleteDialogState();
}

class _ConfirmDeleteDialogState extends State<_ConfirmDeleteDialog> {
  final _cancelFocus = FocusNode(debugLabel: 'confirm-delete-cancel');
  final _confirmFocus = FocusNode(debugLabel: 'confirm-delete-confirm');

  @override
  void dispose() {
    _cancelFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _close({required bool confirmed}) =>
      Navigator.of(context).pop(confirmed);

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft):
            _cancelFocus.requestFocus,
        const SingleActivator(LogicalKeyboardKey.arrowRight):
            _confirmFocus.requestFocus,
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _close(confirmed: false),
      },
      child: AlertDialog(
        title: Text(widget.title),
        content: Text(widget.message),
        actions: [
          TextButton(
            focusNode: _cancelFocus,
            onPressed: () => _close(confirmed: false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            focusNode: _confirmFocus,
            autofocus: true,
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => _close(confirmed: true),
            child: Text(widget.confirmLabel),
          ),
        ],
      ),
    );
  }
}
