import 'package:billing_baba/core/theme/app_scroll_behavior.dart';
import 'package:flutter/material.dart';

/// Wider, always-visible scrollbar for desktop list and grid scrolling.
class DesktopScrollbar extends StatelessWidget {
  const DesktopScrollbar({
    required this.controller,
    required this.child,
    super.key,
  });

  final ScrollController controller;
  final Widget child;

  static const double thickness = 10;

  @override
  Widget build(BuildContext context) {
    return ScrollbarTheme(
      data: ScrollbarTheme.of(context).copyWith(
        thickness: WidgetStateProperty.all(thickness),
      ),
      child: AppScrollbar(
        controller: controller,
        child: child,
      ),
    );
  }
}
