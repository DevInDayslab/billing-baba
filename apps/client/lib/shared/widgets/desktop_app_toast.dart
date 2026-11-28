import 'dart:async';

import 'package:billing_baba/core/routing/app_navigator_key.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/shared/layout/dashboard_layout.dart';
import 'package:flutter/material.dart';

const _toastBorderRadius = BorderRadius.all(Radius.circular(8));
const _defaultDuration = Duration(seconds: 4);

enum DesktopToastVariant { success, error, info }

/// Builds a [SnackBar] with semantic green (success) or red (error) styling.
SnackBar billingFeedbackSnackBar({
  required String message,
  DesktopToastVariant variant = DesktopToastVariant.error,
  SnackBarBehavior behavior = SnackBarBehavior.fixed,
  Duration duration = _defaultDuration,
  EdgeInsetsGeometry? margin,
  SnackBarAction? action,
}) {
  final style = _styleFor(variant);
  return SnackBar(
    content: Text(
      message,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: style.foregroundColor,
        height: 1.35,
      ),
    ),
    backgroundColor: style.backgroundColor,
    behavior: behavior,
    duration: duration,
    margin: margin,
    action: action,
  );
}

/// Applies green/red feedback styling to plain text [SnackBar]s.
SnackBar normalizeBillingFeedbackSnackBar(SnackBar snackBar) {
  if (_isPhantomSnackBar(snackBar)) return snackBar;

  final message = snackBarContentText(snackBar.content);
  if (message == null || message.isEmpty) return snackBar;

  return billingFeedbackSnackBar(
    message: message,
    variant: variantFromSnackBar(snackBar),
    behavior: snackBar.behavior ?? SnackBarBehavior.fixed,
    duration: snackBar.duration,
    margin: snackBar.margin,
    action: snackBar.action,
  );
}

bool _isPhantomSnackBar(SnackBar snackBar) {
  return snackBar.backgroundColor == Colors.transparent &&
      snackBar.content is SizedBox;
}

/// Desktop-only transient feedback (Vyapar-style top-right toasts).
abstract final class DesktopAppToast {
  static OverlayEntry? _entry;
  static Timer? _autoDismissTimer;
  static VoidCallback? _onClosed;
  static int _showGeneration = 0;

  static void dismiss() {
    _autoDismissTimer?.cancel();
    _autoDismissTimer = null;
    final closed = _onClosed;
    _onClosed = null;
    if (_entry?.mounted ?? false) {
      _entry!.remove();
    }
    _entry = null;
    closed?.call();
  }

  static void _scheduleAutoDismiss(Duration duration, int generation) {
    _autoDismissTimer?.cancel();
    _autoDismissTimer = null;
    if (duration <= Duration.zero) return;
    _autoDismissTimer = Timer(duration, () {
      if (generation != _showGeneration) return;
      dismiss();
    });
  }

  /// Resolves how long a mapped [SnackBar] should stay visible in the desktop toast.
  static Duration autoDismissDurationFor(SnackBar snackBar) {
    if (snackBar.persist && snackBar.action != null) {
      return Duration.zero;
    }
    if (snackBar.duration <= Duration.zero) {
      return _defaultDuration;
    }
    return snackBar.duration;
  }

  static void show({
    required BuildContext context,
    required String message,
    DesktopToastVariant variant = DesktopToastVariant.error,
    Duration duration = _defaultDuration,
    String? actionLabel,
    VoidCallback? onAction,
    VoidCallback? onClosed,
  }) {
    dismiss();
    _onClosed = onClosed;
    final generation = ++_showGeneration;

    final overlay = _resolveOverlay(context);
    if (overlay == null) {
      onClosed?.call();
      return;
    }
    final style = _styleFor(variant);

    _entry = OverlayEntry(
      builder: (overlayContext) {
        final top =
            MediaQuery.viewPaddingOf(overlayContext).top +
            DashboardLayout.menuBarHeight +
            12;
        return Positioned(
          top: top,
          right: 16,
          child: Material(
            elevation: 4,
            shadowColor: Colors.black26,
            borderRadius: _toastBorderRadius,
            color: Colors.transparent,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: style.backgroundColor,
                borderRadius: _toastBorderRadius,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(style.icon, color: style.foregroundColor, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          message,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: style.foregroundColor,
                            height: 1.35,
                          ),
                        ),
                      ),
                      if (actionLabel != null && onAction != null) ...[
                        const SizedBox(width: 4),
                        TextButton(
                          onPressed: () {
                            dismiss();
                            onAction();
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: style.actionColor,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(actionLabel),
                        ),
                      ],
                      IconButton(
                        onPressed: dismiss,
                        icon: Icon(
                          Icons.close,
                          color: style.foregroundColor,
                          size: 18,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        tooltip: 'Dismiss',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    overlay.insert(_entry!);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (generation != _showGeneration) return;
      if (!(_entry?.mounted ?? false)) return;
      _scheduleAutoDismiss(duration, generation);
    });
  }

  static OverlayState? _resolveOverlay(BuildContext context) {
    if (context.mounted) {
      final fromContext = Overlay.maybeOf(context, rootOverlay: true);
      if (fromContext != null) return fromContext;
    }

    final navigator = rootNavigatorKey.currentState;
    if (navigator?.overlay != null) {
      return navigator!.overlay;
    }

    final navContext = rootNavigatorKey.currentContext;
    if (navContext != null && navContext.mounted) {
      return Overlay.maybeOf(navContext, rootOverlay: true);
    }

    return null;
  }

  static void showFromSnackBar(
    BuildContext context,
    SnackBar snackBar, {
    VoidCallback? onClosed,
  }) {
    final message = snackBarContentText(snackBar.content);
    if (message == null || message.isEmpty) {
      onClosed?.call();
      return;
    }

    final action = snackBar.action;
    show(
      context: context,
      message: message,
      variant: variantFromSnackBar(snackBar),
      duration: autoDismissDurationFor(snackBar),
      actionLabel: action?.label,
      onAction: action?.onPressed,
      onClosed: onClosed,
    );
  }
}

class _DesktopToastStyle {
  const _DesktopToastStyle({
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.actionColor,
  });

  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color actionColor;
}

_DesktopToastStyle _styleFor(DesktopToastVariant variant) {
  switch (variant) {
    case DesktopToastVariant.success:
      return const _DesktopToastStyle(
        icon: Icons.check_circle,
        backgroundColor: AppColors.success,
        foregroundColor: Colors.white,
        actionColor: Colors.white,
      );
    case DesktopToastVariant.error:
    case DesktopToastVariant.info:
      return const _DesktopToastStyle(
        icon: Icons.error_outline,
        backgroundColor: AppColors.error,
        foregroundColor: Colors.white,
        actionColor: Colors.white,
      );
  }
}

/// Best-effort text extraction from [SnackBar.content].
String? snackBarContentText(Widget content) {
  if (content is Text) {
    if (content.data != null) return content.data;
    return content.textSpan?.toPlainText();
  }
  if (content is DefaultTextStyle) {
    return snackBarContentText(content.child);
  }
  return null;
}

DesktopToastVariant variantFromSnackBar(SnackBar snackBar) {
  final background = snackBar.backgroundColor;
  if (background != null) {
    if (background == AppColors.error ||
        background == AppColors.danger ||
        _isRed(background)) {
      return DesktopToastVariant.error;
    }
    if (background == AppColors.success || _isGreen(background)) {
      return DesktopToastVariant.success;
    }
  }

  final message = snackBarContentText(snackBar.content);
  if (message != null && message.isNotEmpty) {
    return inferToastVariantFromMessage(message);
  }

  return DesktopToastVariant.error;
}

/// Maps feedback copy to green (success) or red (warning/error) toasts.
DesktopToastVariant inferToastVariantFromMessage(String message) {
  final lower = message.trim().toLowerCase();
  if (lower.isEmpty) return DesktopToastVariant.error;

  if (RegExp(
        r'\b(failed|failure|error|invalid|unable|cannot|not found|already exists)\b',
      ).hasMatch(lower) ||
      lower.contains('unsuccessful')) {
    return DesktopToastVariant.error;
  }

  if (RegExp(r'\bsuccessfully\b').hasMatch(lower) ||
      RegExp(r'\bsuccess\b').hasMatch(lower) ||
      RegExp(
        r'\b(joined|added|saved|created|updated|completed|copied|sent|restored)\b',
      ).hasMatch(lower)) {
    return DesktopToastVariant.success;
  }

  return DesktopToastVariant.error;
}

bool _isRed(Color color) {
  return color.r > 0.6 && color.g < 0.4 && color.b < 0.4;
}

bool _isGreen(Color color) {
  return color.g > 0.5 && color.r < 0.5;
}
