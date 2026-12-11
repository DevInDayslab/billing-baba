import 'dart:async';

import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/account_deletion_provider.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/data/account_deletion_repository.dart';
import 'package:billing_baba/features/auth/presentation/shared/account_owner_otp_dialog.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Account deletion, the same on every platform (App Store guideline
/// 5.1.1(v)):
///
/// 1. the user reads what will be deleted and types DELETE;
/// 2. an OTP sent to the account's mobile number proves it is the owner;
/// 3. the server schedules the deletion after a cooling-off period and signs
///    the account out on every device. Signing in again during that period
///    asks whether to cancel the deletion (see PendingAccountDeletionListener).
///
/// When the period ends the server erases the account; every signed-in device
/// is then signed out, wiped and told why (see AccountDeletedNoticeListener).
abstract final class DeleteAccountFlow {
  static const confirmWord = 'DELETE';

  static const deletedItems = <String>[
    'Your account and sign-in',
    'Every business you own',
    'Customers, suppliers and items in those businesses',
    'Invoices, payments, expenses and reports',
    'Uploaded photos and files',
    'Data stored on your devices',
  ];

  static const retainedNote =
      'Subscription and payment records are kept without your name or '
      'business details, as required for tax and accounting.';

  static String formatDate(DateTime date) =>
      DateFormat('d MMM yyyy, h:mm a').format(date.toLocal());

  /// Asks for confirmation and an OTP, then schedules the deletion.
  static Future<void> start(BuildContext context, WidgetRef ref) async {
    final current = ref.read(accountDeletionProvider).value;
    if (current?.scheduledAt != null) {
      await showScheduled(context, ref, current!.scheduledAt!);
      return;
    }
    final graceDays = current?.graceDays ?? 7;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmDialog(graceDays: graceDays),
    );
    if (confirmed != true || !context.mounted) return;

    final verification = await showAccountOwnerOtpDialog(
      context,
      title: 'Verify to delete account',
      confirmLabel: 'Delete account',
      destructive: true,
    );
    if (verification == null || !context.mounted) return;

    final status = await _submit(
      context,
      busyText: 'Scheduling account deletion…',
      action: () =>
          ref.read(accountDeletionProvider.notifier).request(verification),
      onRetry: () => start(context, ref),
    );
    final scheduledAt = status?.scheduledAt;
    if (scheduledAt != null && context.mounted) {
      await _showSignedOut(context, scheduledAt);
      // The account cannot be used while it waits to be deleted.
      await ref.read(authProvider.notifier).logout();
    }
  }

  /// Deletion is scheduled and this device is about to be signed out.
  static Future<void> _showSignedOut(BuildContext context, DateTime at) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.schedule, size: 32),
        title: const Text('Account deletion scheduled'),
        content: Text(
          'Your account and all its data will be permanently deleted on '
          '${formatDate(at)}.\n\n'
          'You will now be signed out on all your devices. If you change '
          'your mind, sign in again before then: signing in cancels the '
          'deletion.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK, sign me out'),
          ),
        ],
      ),
    );
  }

  /// Asks for an OTP, then cancels the pending deletion.
  static Future<void> cancel(BuildContext context, WidgetRef ref) async {
    final verification = await showAccountOwnerOtpDialog(
      context,
      title: 'Verify to cancel deletion',
      confirmLabel: 'Cancel deletion',
    );
    if (verification == null || !context.mounted) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    final status = await _submit(
      context,
      busyText: 'Cancelling account deletion…',
      action: () =>
          ref.read(accountDeletionProvider.notifier).cancel(verification),
      onRetry: () => cancel(context, ref),
    );
    if (status != null && !status.isScheduled) {
      messenger?.showSnackBar(
        const SnackBar(
          content: Text(
            'Account deletion cancelled. Your account and data are safe.',
          ),
        ),
      );
    }
  }

  static Future<AccountDeletionStatus?> _submit(
    BuildContext context, {
    required String busyText,
    required Future<AccountDeletionStatus> Function() action,
    required VoidCallback onRetry,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 16),
                Expanded(child: Text(busyText)),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final status = await action();
      navigator.pop();
      return status;
    } on Object catch (error) {
      navigator.pop();
      messenger?.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(_errorMessage(error)),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () {
              if (context.mounted) onRetry();
            },
          ),
        ),
      );
      return null;
    }
  }

  static String _errorMessage(Object error) {
    if (error is DioException) {
      switch (ApiErrorParser.errorCode(error)) {
        case 'OTP_INVALID':
        case 'OTP_REQUIRED':
          return 'The OTP could not be verified. Nothing was changed. '
              'Please try again.';
        case 'OTP_PHONE_MISMATCH':
          return "The OTP was not sent to this account's mobile number. "
              'Nothing was changed.';
        case 'RATE_LIMITED':
          return 'Too many attempts. Wait a minute and try again.';
      }
      if (ApiErrorParser.isOffline(error)) {
        return "You're offline. Nothing was changed. Connect to the internet "
            'and try again.';
      }
    }
    return 'Something went wrong. Nothing was changed. Please try again.';
  }

  /// Tells the user when the account will be deleted, with a way to cancel.
  static Future<void> showScheduled(
    BuildContext context,
    WidgetRef ref,
    DateTime at,
  ) async {
    final cancelRequested = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.schedule, size: 32),
        title: const Text('Account deletion scheduled'),
        content: Text(
          'Your account and all its data will be permanently deleted on '
          '${formatDate(at)}.\n\n'
          'You can cancel it now (an OTP is needed).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cancel deletion'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (cancelRequested == true && context.mounted) {
      await cancel(context, ref);
    }
  }
}

class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog({required this.graceDays});

  final int graceDays;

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
    final days = widget.graceDays == 1 ? '1 day' : '${widget.graceDays} days';
    return AlertDialog(
      title: const Text('Delete account permanently?'),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('The following will be permanently deleted:'),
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
            'For your safety, the deletion happens $days after you confirm '
            'with an OTP. You will be signed out on all devices right away; '
            'signing in again before then cancels the deletion. After that '
            'it cannot be undone.',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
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
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
