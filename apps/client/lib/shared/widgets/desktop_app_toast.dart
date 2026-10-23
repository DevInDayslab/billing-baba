import 'dart:async';

import 'package:billing_baba/core/routing/app_navigator_key.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/shared/layout/dashboard_layout.dart';
import 'package:flutter/material.dart';

const _toastBorderRadius = BorderRadius.all(Radius.circular(8));
const _defaultDuration = Duration(seconds: 4);
const _sheetsActionColor = Color(0xFF8AB4F8);

enum DesktopToastVariant { success, error, info }

/// Desktop-only transient feedback (Vyapar-style top-right toasts).
abstract final class DesktopAppToast {
  static OverlayEntry? _entry;
  static Timer? _autoDismissTimer;
  static VoidCallback? _onClosed;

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

  static void show({
    required BuildContext context,
    required String message,
    DesktopToastVariant variant = DesktopToastVariant.info,
    Duration duration = _defaultDuration,
    String? actionLabel,
    VoidCallback? onAction,
    VoidCallback? onClosed,
  }) {
    dismiss();
    _onClosed = onClosed;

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
                color: AppColors.surface,
                borderRadius: _toastBorderRadius,
                border: Border.all(color: style.borderColor),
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
                            foregroundColor: _sheetsActionColor,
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
    if (duration > Duration.zero) {
      _autoDismissTimer = Timer(duration, dismiss);
    }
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
      duration: snackBar.duration,
      actionLabel: action?.label,
      onAction: action?.onPressed,
      onClosed: onClosed,
    );
  }
}

class _DesktopToastStyle {
  const _DesktopToastStyle({
    required this.icon,
    required this.foregroundColor,
    required this.borderColor,
  });

  final IconData icon;
  final Color foregroundColor;
  final Color borderColor;
}

_DesktopToastStyle _styleFor(DesktopToastVariant variant) {
  switch (variant) {
    case DesktopToastVariant.success:
      return const _DesktopToastStyle(
        icon: Icons.check_circle,
        foregroundColor: Color(0xFF2E7D32),
        borderColor: Color(0xFFA5D6A7),
      );
    case DesktopToastVariant.error:
      return const _DesktopToastStyle(
        icon: Icons.error_outline,
        foregroundColor: AppColors.error,
        borderColor: Color(0xFFEF9A9A),
      );
    case DesktopToastVariant.info:
      return const _DesktopToastStyle(
        icon: Icons.info_outline,
        foregroundColor: AppColors.textPrimary,
        borderColor: AppColors.chipBorder,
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
  if (background == null) {
    return DesktopToastVariant.info;
  }
  if (background == AppColors.error || _isRed(background)) {
    return DesktopToastVariant.error;
  }
  if (_isGreen(background)) {
    return DesktopToastVariant.success;
  }
  if (background == AppColors.textPrimary || background == const Color(0xFF323232)) {
    return DesktopToastVariant.info;
  }
  return DesktopToastVariant.info;
}

bool _isRed(Color color) {
  return color.r > 0.6 && color.g < 0.4 && color.b < 0.4;
}

bool _isGreen(Color color) {
  return color.g > 0.5 && color.r < 0.5;
}
