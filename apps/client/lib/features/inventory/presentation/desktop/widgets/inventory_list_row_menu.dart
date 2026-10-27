import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/shared/sales_action_menu_button.dart';
import 'package:flutter/material.dart';

/// Instant ⋮ row menu ([MenuAnchor] + root overlay). Avoids [PopupMenuButton]
/// route delay and must not share the row's select-on-tap gesture.
class InventoryListRowMenu extends StatelessWidget {
  const InventoryListRowMenu({
    this.items,
    this.onSelected,
    super.key,
  });

  final List<String>? items;
  final ValueChanged<String>? onSelected;

  static const _defaultItems = ['Edit', 'Delete'];

  static String _menuLabel(String value) {
    if (value == 'Edit') return 'View/Edit';
    return value;
  }

  @override
  Widget build(BuildContext context) {
    final labels = items ?? _defaultItems;
    return SalesActionMenuButton(
      useRootOverlay: true,
      menuMinWidth: inventoryListRowPopupMenuMinWidth,
      menuAlignmentOffset: inventoryListRowMenuAnchorOffset,
      menuItemMinHeight: 36,
      tooltip: null,
      iconButtonConstraints: const BoxConstraints(
        minWidth: inventoryListRowMenuWidth,
        minHeight: inventoryListRowMenuWidth,
        maxWidth: inventoryListRowMenuWidth,
        maxHeight: inventoryListRowMenuWidth,
      ),
      items: [
        for (final label in labels)
          SalesActionMenuItem(
            label: _menuLabel(label),
            isDestructive: label == 'Delete',
            onSelected: () async {
              if (onSelected != null) {
                onSelected!(label);
                return;
              }
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('$label coming soon')),
              );
            },
          ),
      ],
    );
  }
}
