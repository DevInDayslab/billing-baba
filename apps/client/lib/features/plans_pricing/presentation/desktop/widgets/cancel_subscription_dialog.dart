import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Confirms subscription cancellation (no refund, immediate lockout).
Future<bool> showCancelSubscriptionDialog(BuildContext context) {
  return showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cancel subscription?'),
          content: const Text(
            'Your subscription will be cancelled immediately and Pro features '
            'will be turned off. No refund will be issued for the remaining '
            'period.',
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
