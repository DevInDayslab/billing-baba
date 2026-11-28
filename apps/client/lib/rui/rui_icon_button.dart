import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/rui/rui_metrics.dart';
import 'package:flutter/material.dart';

/// Borderless POS bill toolbar icon (matches pre-RUI header actions).
class RuiIconButton extends StatelessWidget {
  const RuiIconButton({
    required this.icon,
    required this.tooltip,
    this.onPressed,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;

    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: RuiMetrics.iconActionIconSize),
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints.tightFor(
          width: RuiMetrics.iconActionSize,
          height: RuiMetrics.iconActionSize,
        ),
        style:
            IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ).copyWith(
              foregroundColor: WidgetStateProperty.resolveWith((states) {
                if (!enabled) {
                  return AppColors.textSecondary.withValues(alpha: 0.35);
                }
                if (states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused) ||
                    states.contains(WidgetState.pressed)) {
                  return AppColors.primary;
                }
                return AppColors.textSecondary;
              }),
            ),
      ),
    );
  }
}
