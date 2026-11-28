import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/presentation/widgets/low_stock_confirm_dialog.dart';
import 'package:billing_baba/features/sales/utils/sale_low_stock_validation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Returns `true` when the sale may proceed (no dialog or user chose YES).
Future<bool> confirmSaleLowStockBeforeFinalize(
  BuildContext context,
  WidgetRef ref,
  List<SaleLineItem> items,
) async {
  final names = collectSaleItemsGoingBelowMinStock(ref, items);
  if (names.isEmpty) return true;

  final result = await showLowStockConfirmDialog(
    context,
    itemNames: names,
  );
  if (!context.mounted) return false;
  if (result == null || !result.proceed) return false;

  if (result.doNotShowAgain) {
    await ref
        .read(itemSettingsProvider.notifier)
        .patch(
          (settings) => settings.copyWithVyapar(
            (vy) => vy.copyWith(lowStockDialogSuppressed: true),
          ),
          silent: true,
        );
  }

  return true;
}
