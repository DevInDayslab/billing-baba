import 'package:billing_baba/features/inventory/models/product_transaction_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_product_transaction_table_actions.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/shared/sales_action_menu_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Row overflow menu for the inventory product transactions table.
class InventoryProductTransactionActionsMenu extends ConsumerWidget {
  const InventoryProductTransactionActionsMenu({
    required this.transaction,
    required this.unitLabel,
    super.key,
  });

  final ProductTransaction transaction;
  final String unitLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SalesActionMenuButton(
      useRootOverlay: true,
      menuMinWidth: inventoryPopupMenuConstraints.minWidth,
      menuAlignmentOffset: inventoryListRowMenuAnchorOffset,
      menuItemMinHeight: 36,
      iconButtonConstraints: const BoxConstraints(
        minWidth: inventoryListRowMenuWidth,
        minHeight: inventoryListRowMenuWidth,
        maxWidth: inventoryListRowMenuWidth,
        maxHeight: inventoryListRowMenuWidth,
      ),
      items: InventoryProductTransactionTableActions.buildMenuItems(
        transaction: transaction,
        unitLabel: unitLabel,
        context: context,
        ref: ref,
      ),
    );
  }
}
