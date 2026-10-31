import 'dart:async';

import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/search/application/search_dialog_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// What happens when the user clicks a rotating sidebar search hint.
enum SearchBarRotatingHintAction {
  openSearchDialog,
  goRoute,
  pushRoute,
}

/// One label shown in the sidebar search field when it is idle.
///
/// Add or reorder entries in [SearchBarRotatingHints.hints] to change the cycle.
final class SearchBarRotatingHint {
  const SearchBarRotatingHint({
    required this.label,
    required this.action,
    this.route,
    this.showSearchShortcut = false,
  }) : assert(
         action != SearchBarRotatingHintAction.openSearchDialog || route == null,
         'Search dialog hints must not set route',
       ),
       assert(
         action == SearchBarRotatingHintAction.openSearchDialog ||
             route != null,
         'Route hints must set route',
       );

  final String label;
  final SearchBarRotatingHintAction action;
  final String? route;

  /// Reserved for layouts that embed the shortcut next to the label.
  final bool showSearchShortcut;
}

/// Runs the action tied to a rotating hint (navigation or command palette).
void activateSearchBarRotatingHint(
  BuildContext context,
  WidgetRef ref,
  SearchBarRotatingHint hint,
) {
  switch (hint.action) {
    case SearchBarRotatingHintAction.openSearchDialog:
      ref.read(searchDialogProvider.notifier).open(context);
    case SearchBarRotatingHintAction.goRoute:
      if (hint.route != null) context.go(hint.route!);
    case SearchBarRotatingHintAction.pushRoute:
      if (hint.route != null) unawaited(context.push(hint.route!));
  }
}

/// Catalog and timing for the sidebar search hint carousel.
abstract final class SearchBarRotatingHints {
  static const rotationInterval = Duration(seconds: 4);

  /// Edit this list to add, remove, or reorder rotating placeholders.
  static const hints = <SearchBarRotatingHint>[
    SearchBarRotatingHint(
      label: 'Open Anything',
      action: SearchBarRotatingHintAction.openSearchDialog,
    ),
    SearchBarRotatingHint(
      label: 'Open Sale',
      action: SearchBarRotatingHintAction.goRoute,
      route: AppRoutes.saleInvoices,
    ),
    SearchBarRotatingHint(
      label: 'Open Purchase',
      action: SearchBarRotatingHintAction.goRoute,
      route: AppRoutes.purchaseBills,
    ),
    SearchBarRotatingHint(
      label: 'Open Party',
      action: SearchBarRotatingHintAction.goRoute,
      route: AppRoutes.partyDetails,
    ),
    SearchBarRotatingHint(
      label: 'Open Items',
      action: SearchBarRotatingHintAction.goRoute,
      route: AppRoutes.items,
    ),
    SearchBarRotatingHint(
      label: 'Open Reports',
      action: SearchBarRotatingHintAction.goRoute,
      route: AppRoutes.reports,
    ),
  ];
}
