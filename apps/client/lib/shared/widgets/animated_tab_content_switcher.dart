import 'package:flutter/material.dart';

/// Quick cross-fade with a subtle horizontal slide for tab panel content.
class AnimatedTabContentSwitcher extends StatelessWidget {
  const AnimatedTabContentSwitcher({
    required this.tabKey,
    required this.slideDirection,
    required this.child,
    this.duration = const Duration(milliseconds: 220),
    super.key,
  });

  final Object tabKey;

  /// `-1` enters from the left, `1` from the right, `0` fade-only.
  final int slideDirection;
  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) {
        return currentChild ?? const SizedBox.shrink();
      },
      transitionBuilder: (child, animation) {
        final slideAnimation = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );

        Widget transitioned = FadeTransition(opacity: animation, child: child);

        if (slideDirection != 0) {
          transitioned = SlideTransition(
            position: Tween<Offset>(
              begin: Offset(0.1 * slideDirection, 0),
              end: Offset.zero,
            ).animate(slideAnimation),
            child: transitioned,
          );
        }

        return ClipRect(child: transitioned);
      },
      child: KeyedSubtree(
        key: ValueKey(tabKey),
        child: child,
      ),
    );
  }
}
