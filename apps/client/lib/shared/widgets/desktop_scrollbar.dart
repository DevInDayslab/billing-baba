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
        radius: const Radius.circular(6),
        thumbVisibility: WidgetStateProperty.all(true),
        trackVisibility: WidgetStateProperty.all(false),
        interactive: true,
      ),
      child: Scrollbar(
        controller: controller,
        thumbVisibility: true,
        interactive: true,
        child: child,
      ),
    );
  }
}
