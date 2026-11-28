import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:billing_baba/features/sales/models/transaction_form_extras.dart';
import 'package:billing_baba/features/sales/utils/sale_line_item_tax.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Settings → Transaction: taxes, discounts, round-off, billing type.
class SaleTransactionTotalsSettings {
  const SaleTransactionTotalsSettings({
    this.transactionWiseTax = false,
    this.transactionWiseDiscount = false,
    this.roundOffTransactionAmount = true,
    this.roundOffToValue = 1,
    this.roundOffMode = RoundOffMode.nearest,
    this.billingFormMode = SaleBillingFormMode.fullSale,
    this.lineTaxOptions = SaleLineTaxOptions.standard,
  });

  factory SaleTransactionTotalsSettings.from({
    required SaleInvoiceSettings saleSettings,
    required ItemSettings itemSettings,
  }) {
    return SaleTransactionTotalsSettings(
      transactionWiseTax: saleSettings.transactionWiseTax,
      transactionWiseDiscount: saleSettings.transactionWiseDiscount,
      roundOffTransactionAmount: saleSettings.roundOffTransactionAmount,
      roundOffToValue: saleSettings.roundOffToValue,
      roundOffMode: saleSettings.formExtras.roundOffMode,
      billingFormMode: saleSettings.billingFormMode,
      lineTaxOptions: SaleLineTaxOptions(
        calculateTaxBasedOnMrp:
            itemSettings.vyapar.mrpEnabled &&
            itemSettings.itemWiseTax &&
            itemSettings.calculateTaxBasedOnMrp,
      ),
    );
  }

  final bool transactionWiseTax;
  final bool transactionWiseDiscount;
  final bool roundOffTransactionAmount;
  final int roundOffToValue;
  final RoundOffMode roundOffMode;
  final SaleBillingFormMode billingFormMode;
  final SaleLineTaxOptions lineTaxOptions;

  bool get isLiteSale => billingFormMode == SaleBillingFormMode.liteSale;
}

final saleTransactionTotalsSettingsProvider =
    Provider<SaleTransactionTotalsSettings>((ref) {
      final settings = ref.watch(saleInvoiceSettingsProvider);
      final itemSettings =
          ref.watch(itemSettingsProvider).value ?? ItemSettings.defaults();
      return settings.when(
        data: (saleSettings) => SaleTransactionTotalsSettings.from(
          saleSettings: saleSettings,
          itemSettings: itemSettings,
        ),
        loading: () => const SaleTransactionTotalsSettings(),
        error: (_, _) => const SaleTransactionTotalsSettings(),
      );
    });
