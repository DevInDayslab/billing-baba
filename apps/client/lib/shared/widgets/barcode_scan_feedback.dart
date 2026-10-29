import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:flutter/material.dart';

/// Shared snackbars for barcode scan outcomes on POS / invoice surfaces.
void showBarcodeNotFoundSnackBar(BuildContext context, [String? barcode]) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final suffix = (barcode != null && barcode.isNotEmpty) ? ' ($barcode)' : '';
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      billingFeedbackSnackBar(
        message: 'No item found for this barcode$suffix',
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        margin: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
      ),
    );
}

void showBarcodeAddedSnackBar(BuildContext context, String itemName) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      billingFeedbackSnackBar(
        message: 'Added $itemName',
        variant: DesktopToastVariant.success,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 1),
        margin: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
      ),
    );
}
