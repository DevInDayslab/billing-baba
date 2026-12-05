import 'package:flutter/material.dart';

/// Optional extra bottom padding for settings scroll views (mobile shell only).
///
/// When absent, [maybeBottom] returns 0 so desktop layout is unchanged.
class SettingsScrollInsets extends InheritedWidget {
  const SettingsScrollInsets({
    required this.bottom,
    required super.child,
    super.key,
  });

  final double bottom;

  static double maybeBottom(BuildContext context) {
    final widget = context
        .dependOnInheritedWidgetOfExactType<SettingsScrollInsets>();
    return widget?.bottom ?? 0;
  }

  static EdgeInsets scrollPadding(
    BuildContext context,
    EdgeInsets base,
  ) {
    final extra = maybeBottom(context);
    if (extra <= 0) return base;
    return base.copyWith(bottom: base.bottom + extra);
  }

  @override
  bool updateShouldNotify(SettingsScrollInsets oldWidget) {
    return oldWidget.bottom != bottom;
  }
}
