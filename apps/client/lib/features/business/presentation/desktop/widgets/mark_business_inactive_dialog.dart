import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

Future<bool?> showMarkBusinessInactiveDialog(
  BuildContext context, {
  required String companyName,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _MarkBusinessInactiveDialog(companyName: companyName),
  );
}

class _MarkBusinessInactiveDialog extends StatelessWidget {
  const _MarkBusinessInactiveDialog({required this.companyName});

  final String companyName;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
      title: Text(
        'Mark as inactive',
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
      content: Text(
        '"$companyName" will move to Inactive Companies. You can mark it '
        'active again anytime from that tab.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppColors.textSecondary,
          height: 1.45,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          child: const Text('Mark inactive'),
        ),
      ],
    );
  }
}
