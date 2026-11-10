import 'package:billing_baba/features/pricing/models/price_tier.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';

/// Resolves which pricing tier applies for a sale line (party, toggle, min qty).
String? resolveSaleLinePriceTier({
  required bool itemWholesaleSettingEnabled,
  required bool invoiceWholesaleToggle,
  required String? partyPriceTier,
  required double lineQty,
  required double minWholesaleQty,
  required Map<String, double> tierPrices,
}) {
  if (invoiceWholesaleToggle) return PriceTier.wholesale;

  final partyTier = PriceTier.normalizeTierKey(partyPriceTier);
  if (partyTier != PriceTier.retail) {
    return partyTier;
  }

  if (!itemWholesaleSettingEnabled) return partyPriceTier;
  if (minWholesaleQty <= 0 || lineQty < minWholesaleQty) return partyPriceTier;

  final wholesale = tierPrices[PriceTier.wholesale];
  if (wholesale == null || wholesale <= 0) return partyPriceTier;

  return PriceTier.wholesale;
}

/// Re-applies catalog unit price from tier rules when qty crosses wholesale min.
SaleLineItem repriceSaleLineForWholesaleRules({
  required SaleLineItem line,
  required SaleItemOption catalog,
  required bool itemWholesaleSettingEnabled,
  required bool invoiceWholesaleToggle,
  required String? partyPriceTier,
  double? partyWiseUnitPrice,
}) {
  if (line.priceManuallyOverridden) return line;

  final tier = resolveSaleLinePriceTier(
    itemWholesaleSettingEnabled: itemWholesaleSettingEnabled,
    invoiceWholesaleToggle: invoiceWholesaleToggle,
    partyPriceTier: partyPriceTier,
    lineQty: line.qty,
    minWholesaleQty: catalog.minWholesaleQty,
    tierPrices: catalog.tierPrices,
  );

  final tierPrice = resolveTierPrice(
    salePrice: catalog.salePrice,
    tierPrices: catalog.tierPrices,
    partyTier: tier,
  );

  final useTierPrice =
      tier == PriceTier.wholesale ||
      partyWiseUnitPrice == null ||
      partyWiseUnitPrice <= 0;
  final price = useTierPrice ? tierPrice : partyWiseUnitPrice;

  if ((line.pricePerUnit - price).abs() < 0.0001 &&
      line.catalogUnitPrice == price) {
    return line;
  }

  return line.copyWith(
    pricePerUnit: price,
    catalogUnitPrice: price,
    priceManuallyOverridden: false,
  );
}

/// Resolved unit price for POS / quick calculators (no party tier).
double resolveCatalogSaleUnitPrice({
  required double salePrice,
  required Map<String, double> tierPrices,
  required bool itemWholesaleSettingEnabled,
  required bool invoiceWholesaleToggle,
  required String? partyPriceTier,
  required double qty,
  required double minWholesaleQty,
}) {
  final tier = resolveSaleLinePriceTier(
    itemWholesaleSettingEnabled: itemWholesaleSettingEnabled,
    invoiceWholesaleToggle: invoiceWholesaleToggle,
    partyPriceTier: partyPriceTier,
    lineQty: qty,
    minWholesaleQty: minWholesaleQty,
    tierPrices: tierPrices,
  );
  return resolveTierPrice(
    salePrice: salePrice,
    tierPrices: tierPrices,
    partyTier: tier,
  );
}
