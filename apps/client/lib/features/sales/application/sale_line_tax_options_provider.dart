import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/sales/utils/sale_line_item_tax.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final saleLineTaxOptionsProvider = Provider<SaleLineTaxOptions>((ref) {
  final settings =
      ref.watch(itemSettingsProvider).value ?? ItemSettings.defaults();
  final vyapar = settings.vyapar;
  return SaleLineTaxOptions(
    calculateTaxBasedOnMrp:
        vyapar.mrpEnabled &&
        settings.itemWiseTax &&
        settings.calculateTaxBasedOnMrp,
  );
});
