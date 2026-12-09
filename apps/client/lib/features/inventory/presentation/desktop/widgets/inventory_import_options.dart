import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_toolbar_add_item_button.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Which catalog list an add-button dropdown belongs to.
enum CatalogImportKind {
  services('Import Services', AppRoutes.utilitiesImportServices),
  categories('Import Categories', AppRoutes.utilitiesImportCategories),
  brands('Import Brands', AppRoutes.utilitiesImportBrands),
  units('Import Units', AppRoutes.utilitiesImportUnits);

  const CatalogImportKind(this.label, this.route);

  final String label;
  final String route;
}

/// The single import entry shown in the dropdown of the current tab.
List<InventoryImportOption> buildCatalogImportOptions(
  BuildContext context,
  CatalogImportKind kind,
) => [
  InventoryImportOption(
    label: kind.label,
    onTap: () => context.push(kind.route),
  ),
];
