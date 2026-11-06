import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Confirms subscription cancellation. Access ends immediately and the
/// unused period is not refunded.
Future<bool> showCancelSubscriptionDialog(
  BuildContext context, {
  int? remainingDays,
  String? expiresOnLabel,
}) {
  return showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cancel subscription?'),
          content: Text(
            _cancelSubscriptionMessage(
              remainingDays: remainingDays,
              expiresOnLabel: expiresOnLabel,
            ),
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
              child: const Text('Yes, cancel'),
            ),
          ],
        ),
      )
      .then((value) => value ?? false);
}

String _cancelSubscriptionMessage({
  int? remainingDays,
  String? expiresOnLabel,
}) {
  final buffer = StringBuffer();
  if (remainingDays != null && remainingDays > 0) {
    if (remainingDays >= 60) {
      final months = (remainingDays / 30).round();
      buffer.write(
        'You still have about $months months of this subscription left',
      );
    } else if (remainingDays >= 30) {
      buffer.write('You still have about 1 month of this subscription left');
    } else if (remainingDays == 1) {
      buffer.write('You still have 1 day of this subscription left');
    } else {
      buffer.write(
        'You still have $remainingDays days of this subscription left',
      );
    }
    if (expiresOnLabel != null) {
      buffer.write(' (until $expiresOnLabel)');
    }
    buffer.write('. ');
  } else if (expiresOnLabel != null) {
    buffer.write('Your subscription runs until $expiresOnLabel. ');
  }

  buffer.write(
    'Cancelling does not refund the amount already paid. '
    'Access to Billing Baba ends as soon as the subscription is cancelled.',
  );
  return buffer.toString();
}
