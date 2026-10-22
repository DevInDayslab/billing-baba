import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:flutter/material.dart';

const _toastDuration = Duration(seconds: 4);

/// Shows a small success note at the top-right of the screen (desktop).
void showTransactionSuccessToast(
  BuildContext context, {
  String message = 'Transaction completed successfully',
}) {
  if (!AppPlatform.current.isDesktop) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    return;
  }
  DesktopAppToast.show(
    context: context,
    message: message,
    variant: DesktopToastVariant.success,
    duration: const Duration(seconds: 3),
  );
}

/// Root-overlay toast for validation while modals are open (desktop top-right).
void showOverlaySnackBar(
  BuildContext context, {
  required String message,
  Duration duration = _toastDuration,
}) {
  if (!AppPlatform.current.isDesktop) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    return;
  }
  DesktopAppToast.show(
    context: context,
    message: message,
    variant: DesktopToastVariant.error,
    duration: duration,
  );
}

/// Shows a dismissible error note at the top-right of the screen (desktop).
void showTransactionErrorToast(
  BuildContext context, {
  required String message,
  Duration duration = _toastDuration,
}) {
  if (!AppPlatform.current.isDesktop) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
    return;
  }
  DesktopAppToast.show(
    context: context,
    message: message,
    variant: DesktopToastVariant.error,
    duration: duration,
  );
}
