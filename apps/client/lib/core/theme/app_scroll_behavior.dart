import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Application-wide scroll behavior: always-visible scrollbars on desktop-class
/// platforms, with colors from [ThemeData.scrollbarTheme].
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
  };

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    switch (getPlatform(context)) {
      case TargetPlatform.android:
      case TargetPlatform.iOS:
        return child;
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
        return Scrollbar(
          controller: details.controller,
          thumbVisibility: true,
          interactive: true,
          child: child,
        );
    }
  }
}

/// Use when a subtree already wraps its scrollable in [Scrollbar] to avoid
/// duplicate thumbs from [AppScrollBehavior].
class SuppressPlatformScrollbarScrollBehavior extends MaterialScrollBehavior {
  const SuppressPlatformScrollbarScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

/// Always-visible scrollbar that respects [ThemeData.scrollbarTheme].
class AppScrollbar extends StatelessWidget {
  const AppScrollbar({
    required this.child,
    super.key,
    this.controller,
    this.notificationPredicate,
  });

  final Widget child;
  final ScrollController? controller;
  final ScrollNotificationPredicate? notificationPredicate;

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: const SuppressPlatformScrollbarScrollBehavior(),
      child: Scrollbar(
        controller: controller,
        thumbVisibility: true,
        interactive: true,
        notificationPredicate:
            notificationPredicate ?? defaultScrollNotificationPredicate,
        child: child,
      ),
    );
  }
}
