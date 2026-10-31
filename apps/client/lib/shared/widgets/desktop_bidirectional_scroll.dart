import 'package:billing_baba/core/theme/app_scroll_behavior.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Vertical + horizontal scrolling for desktop layouts (zoom, wide tables, settings grids).
class DesktopBidirectionalScroll extends StatelessWidget {
  const DesktopBidirectionalScroll({
    required this.child,
    super.key,
    this.padding,
    this.primary = false,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: const _DesktopBidirectionalScrollBehavior(),
      child: AppScrollbar(
        child: SingleChildScrollView(
          primary: primary,
          padding: padding,
          scrollDirection: Axis.vertical,
          child: AppScrollbar(
            notificationPredicate: (notification) => notification.depth == 1,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopBidirectionalScrollBehavior
    extends SuppressPlatformScrollbarScrollBehavior {
  const _DesktopBidirectionalScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
  };
}
