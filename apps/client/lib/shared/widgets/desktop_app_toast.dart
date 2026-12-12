import 'dart:async';

import 'package:billing_baba/core/routing/app_navigator_key.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/shared/layout/dashboard_layout.dart';
import 'package:flutter/material.dart';

const _toastBorderRadius = BorderRadius.all(Radius.circular(8));
const _defaultDuration = Duration(seconds: 4);
const _toastShadow = [
  BoxShadow(color: Color(0x59000000), blurRadius: 24, offset: Offset(0, 10)),
  BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2)),
];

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
            borderRadius: _toastBorderRadius,
            color: Colors.transparent,
            child: DecoratedBox(
              // A pale card with a strong outline stays distinct from the solid
              // red, purple and green buttons underneath it.
              decoration: BoxDecoration(
                color: style.toastBackgroundColor,
                borderRadius: _toastBorderRadius,
                border: Border.all(color: style.toastAccentColor, width: 2),
                boxShadow: _toastShadow,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(style.icon, color: style.toastAccentColor, size: 20),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          message,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: style.toastTextColor,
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
                            foregroundColor: style.toastAccentColor,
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
                          color: style.toastTextColor,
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
    required this.toastBackgroundColor,
    required this.toastAccentColor,
    required this.toastTextColor,
  });

  final IconData icon;
  /// Mobile [SnackBar] colours.
  final Color backgroundColor;
  final Color foregroundColor;

  /// Desktop toast colours.
  final Color toastBackgroundColor;
  final Color toastAccentColor;
  final Color toastTextColor;
}

_DesktopToastStyle _styleFor(DesktopToastVariant variant) {
  switch (variant) {
    case DesktopToastVariant.success:
      return const _DesktopToastStyle(
        icon: Icons.check_circle,
        backgroundColor: AppColors.success,
        foregroundColor: Colors.white,
        toastBackgroundColor: Color(0xFFF0FDF4),
        toastAccentColor: Color(0xFF15803D),
        toastTextColor: Color(0xFF14532D),
      );
    case DesktopToastVariant.error:
    case DesktopToastVariant.info:
      return const _DesktopToastStyle(
        icon: Icons.error_outline,
        backgroundColor: AppColors.error,
        foregroundColor: Colors.white,
        toastBackgroundColor: Color(0xFFFEF2F2),
        toastAccentColor: Color(0xFFB91C1C),
        toastTextColor: Color(0xFF7F1D1D),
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

/// Wording that means something failed or was blocked. Checked first, because
/// errors often contain success words ("could not be deleted").
final _failurePattern = RegExp(
  r'\b(failed|failure|error|invalid|unable|unsuccessful|cannot|not|already|'
  r"could not|couldn't)\b"
  '|^(only|no) '
  r'|\b(was|has been|have been|is) (cancelled|deleted)\b'
  r'|\b(than expected|request cancelled)\b',
);

/// Wording that means the user's action went through.
final _successPattern = RegExp(
  r'\b(success|successfully|joined|added|saved|created|updated|completed|'
  'copied|sent|resent|restored|deleted|removed|cancelled|converted|imported|'
  r'assigned|processed|recorded|parsed)\b'
  r'|\bmarked as (active|inactive)\b'
  r'|\bscheduled for deletion\b'
  r'|\bready to (share|save)\b'
  r'|\binvitation rejected\b'
  '|^(left|moved) ',
);

/// Maps feedback copy to green (success) or red (warning/error) toasts.
DesktopToastVariant inferToastVariantFromMessage(String message) {
  final lower = message.trim().toLowerCase();
  if (_failurePattern.hasMatch(lower)) return DesktopToastVariant.error;
  return _successPattern.hasMatch(lower)
      ? DesktopToastVariant.success
      : DesktopToastVariant.error;
}

bool _isRed(Color color) {
  return color.r > 0.6 && color.g < 0.4 && color.b < 0.4;
}

bool _isGreen(Color color) {
  return color.g > 0.5 && color.r < 0.5;
}
