import 'package:billing_baba/shared/layout/dashboard_layout.dart';
import 'package:flutter/material.dart';

/// Parties desktop chrome — same outer gutters as the home dashboard.
abstract final class PartiesDesktopLayout {
  /// Symmetric vertical inset around the action row (title + buttons).
  static const titleBarVerticalPadding = 3.0;

  static const titleBarPadding = EdgeInsets.fromLTRB(
    DashboardLayout.pageGutterHorizontal,
    titleBarVerticalPadding,
    DashboardLayout.pageGutterHorizontal,
    titleBarVerticalPadding,
  );

  /// Split workspace is flush to the sidebar; only inset right and bottom.
  static const workspacePadding = EdgeInsets.fromLTRB(
    0,
    0,
    DashboardLayout.pageGutterHorizontal,
    DashboardLayout.pageGutterBottom,
  );
}
