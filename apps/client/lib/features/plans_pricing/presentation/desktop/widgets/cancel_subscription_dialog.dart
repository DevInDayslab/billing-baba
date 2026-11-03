import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Confirms subscription cancellation (no refund).
Future<bool> showCancelSubscriptionDialog(
  BuildContext context, {
  required String? expiresAtIso,
}) {
  final expiryLabel = expiresAtIso == null
      ? null
      : DateFormat('d MMM yyyy').format(
          DateTime.parse(expiresAtIso).toLocal(),
        );

  return showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cancel subscription?'),
          content: Text(
            expiryLabel == null
                ? 'Your subscription will be cancelled immediately. '
                      'No refund will be issued for the remaining period.'
                : 'Your subscription will be cancelled. You can keep using '
                      'Billing Baba until $expiryLabel. '
                      'No refund will be issued.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep subscription'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Cancel subscription'),
            ),
          ],
        ),
      )
      .then((value) => value ?? false);
}
