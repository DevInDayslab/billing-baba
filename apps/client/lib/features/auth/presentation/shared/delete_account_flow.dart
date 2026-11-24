import 'dart:async';
import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Confirmation + execution of permanent account deletion.
///
/// Used from the authenticated Profile screen and the business list so both
/// entry points behave identically (App Store guideline 5.1.1(v)).
abstract final class DeleteAccountFlow {
  static const confirmWord = 'DELETE';

  static const deletedItems = <String>[
    'Your account and sign-in',
    'Every business you own',
    'Customers, suppliers and items in those businesses',
    'Invoices, payments, expenses and reports',
    'Uploaded photos and files',
    'Data stored on this device',
  ];

  static const retainedNote =
      'Subscription and payment records are kept without your name or '
      'business details, as required for tax and accounting.';

  /// Shows the confirmation, deletes the account and returns to login.
  /// [onDeleted] runs after a successful deletion (e.g. reset selection state).
  static Future<void> start(
    BuildContext context,
    WidgetRef ref, {
    VoidCallback? onDeleted,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _ConfirmDialog(),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 16),
                Expanded(child: Text('Deleting your account…')),
              ],
            ),
          ),
        ),
      ),
    );
    final navigator = Navigator.of(context, rootNavigator: true);

    try {
      await ref.read(authProvider.notifier).deleteAccount();
      navigator.pop();
      onDeleted?.call();
      router.go(AppRoutes.login);
    } on Object {
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: const Text(
            "We couldn't delete your account. Nothing was changed. "
            'Check your connection and try again.',
          ),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () {
              if (context.mounted) {
                start(context, ref, onDeleted: onDeleted);
              }
            },
          ),
        ),
      );
    }
  }
}

class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog();

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _matches =>
      _controller.text.trim().toUpperCase() == DeleteAccountFlow.confirmWord;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete account permanently?'),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'This cannot be undone. The following will be permanently deleted:',
          ),
          const SizedBox(height: 8),
          for (final item in DeleteAccountFlow.deletedItems)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(child: Text(item)),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Text(
            DeleteAccountFlow.retainedNote,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (AppConfig.useAppleBilling) ...[
            const SizedBox(height: 8),
            Text(
              'Deleting your account does not cancel an Apple subscription. '
              'Cancel it in Settings > Subscriptions to stop future charges.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Type DELETE to confirm',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _matches ? () => Navigator.of(context).pop(true) : null,
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          child: const Text('Delete account'),
        ),
      ],
    );
  }
}
