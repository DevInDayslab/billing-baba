import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/sales/application/sale_line_item_table_settings_provider.dart';
import 'package:billing_baba/features/sales/application/sale_transaction_totals_settings.dart';
import 'package:billing_baba/shared/widgets/mobile/forms/mobile_document_line_edit_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Line-item editor fields for sale-side mobile transaction forms.
MobileDocumentLineEditFields mobileSaleLineEditFields(WidgetRef ref) {
  final table = ref.watch(saleLineItemTableSettingsProvider);
  final itemSettings =
      ref.watch(itemSettingsProvider).value ?? ItemSettings.defaults();
  final totals = ref.watch(saleTransactionTotalsSettingsProvider);
  return MobileDocumentLineEditFields.saleForTransaction(
    table: table,
    itemWiseTax: itemSettings.itemWiseTax,
    itemWiseDiscount: itemSettings.itemWiseDiscount,
    transactionWiseTax: totals.transactionWiseTax,
    transactionWiseDiscount: totals.transactionWiseDiscount,
  );
}

/// Line-item editor fields for purchase-side mobile transaction forms.
MobileDocumentLineEditFields mobilePurchaseLineEditFields(WidgetRef ref) {
  final table = ref.watch(purchaseLineItemTableSettingsProvider);
  final itemSettings =
      ref.watch(itemSettingsProvider).value ?? ItemSettings.defaults();
  final totals = ref.watch(saleTransactionTotalsSettingsProvider);
  return MobileDocumentLineEditFields.purchaseForTransaction(
    table: table,
    itemWiseTax: itemSettings.itemWiseTax,
    transactionWiseTax: totals.transactionWiseTax,
  );
}
