import 'package:flutter/material.dart';

/// First prompt for an outdated install. Pops `true` to continue to the update
/// dialog and `false` for "Later"; a null result means navigation removed it.
class UpdateNoticeDialog extends StatelessWidget {
  const UpdateNoticeDialog({required this.isForced, super.key});

  final bool isForced;

  @override
  Widget build(BuildContext context) {
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !isForced) Navigator.of(context).pop(false);
      },
      child: AlertDialog(
        title: const Text('You are not on the latest version'),
        content: const Text('Update the application now.'),
        actions: [
          if (!isForced)
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Later'),
            ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Update now'),
          ),
        ],
      ),
    );
  }
}
