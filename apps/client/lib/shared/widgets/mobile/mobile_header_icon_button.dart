import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Shared chrome for Home / Items header trailing icons (sync, bell, settings).
abstract final class MobileHeaderIconMetrics {
  static const double iconSize = 22;

  static ButtonStyle buttonStyle() => IconButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    minimumSize: const Size(40, 40),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.standard,
  );
}

/// Header action without badge — same hit area as the notification bell.
class MobileHeaderIconButton extends StatelessWidget {
  const MobileHeaderIconButton({
    required this.icon,
    this.onPressed,
    super.key,
    this.iconColor,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final Color? iconColor;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon),
      color: iconColor ?? AppColors.textPrimary,
      iconSize: MobileHeaderIconMetrics.iconSize,
      style: MobileHeaderIconMetrics.buttonStyle(),
    );
  }
}
