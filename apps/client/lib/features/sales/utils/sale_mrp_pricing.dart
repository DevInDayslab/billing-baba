import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/opening_stock_batch_row.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_discount.dart';
import 'package:billing_baba/features/pricing/models/price_tier.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:billing_baba/features/sales/utils/sale_wholesale_line_price.dart';
import 'package:billing_baba/shared/constants/item_price_limits.dart';

/// MRP used for tax (batch MRP when batch tracking + setting enabled).
double resolveLineEffectiveMrp({
  required SaleItemOption catalog,
  required String batchNo,
  required bool useMrpForBatchTracking,
  double fallbackMrp = 0,
}) {
  final itemMrp = catalog.mrp > 0 ? catalog.mrp : fallbackMrp;
  if (!useMrpForBatchTracking || batchNo.trim().isEmpty) {
    return itemMrp;
  }
  final key = batchNo.trim().toLowerCase();
  for (final row in catalog.openingStockBatches) {
    if (row.batchNo.trim().toLowerCase() != key) continue;
    if (row.mrp > 0) return row.mrp;
    break;
  }
  return itemMrp;
}

double? unitPriceFromMrpAndDiscount({
  required bool calculateSalePriceFromMrpDisc,
  required double mrp,
  required double mrpSaleDiscount,
  required PriceDiscountKind mrpSaleDiscountKind,
  required double mrpWholesaleDiscount,
  required PriceDiscountKind mrpWholesaleDiscountKind,
  required String? priceTier,
  required double fallbackUnitPrice,
}) {
  if (!calculateSalePriceFromMrpDisc || mrp <= 0) return null;

  final wholesale = PriceTier.normalizeTierKey(priceTier) ==
      PriceTier.wholesale;
  final discount = wholesale ? mrpWholesaleDiscount : mrpSaleDiscount;
  final kind = wholesale ? mrpWholesaleDiscountKind : mrpSaleDiscountKind;

  if (discount <= 0) return null;

  return ItemPriceLimits.clamp(
    ItemPricingDiscount.saleFromMrp(
      mrp: mrp,
      discount: discount,
      kind: kind,
    ),
  );
}

double resolveCatalogLineUnitPrice({
  required SaleItemOption catalog,
  required String batchNo,
  required bool calculateSalePriceFromMrpDisc,
  required bool useMrpForBatchTracking,
  required bool itemWholesaleSettingEnabled,
  required bool invoiceWholesaleToggle,
  required String? partyPriceTier,
  required double qty,
}) {
  final tier = resolveSaleLinePriceTier(
    itemWholesaleSettingEnabled: itemWholesaleSettingEnabled,
    invoiceWholesaleToggle: invoiceWholesaleToggle,
    partyPriceTier: partyPriceTier,
    lineQty: qty,
    minWholesaleQty: catalog.minWholesaleQty,
    tierPrices: catalog.tierPrices,
  );
  final tierPrice = resolveTierPrice(
    salePrice: catalog.salePrice,
    tierPrices: catalog.tierPrices,
    partyTier: tier,
  );

  final mrp = resolveLineEffectiveMrp(
    catalog: catalog,
    batchNo: batchNo,
    useMrpForBatchTracking: useMrpForBatchTracking,
  );

  return unitPriceFromMrpAndDiscount(
        calculateSalePriceFromMrpDisc: calculateSalePriceFromMrpDisc,
        mrp: mrp,
        mrpSaleDiscount: catalog.mrpSaleDiscount,
        mrpSaleDiscountKind: catalog.mrpSaleDiscountKind,
        mrpWholesaleDiscount: catalog.mrpWholesaleDiscount,
        mrpWholesaleDiscountKind: catalog.mrpWholesaleDiscountKind,
        priceTier: tier,
        fallbackUnitPrice: tierPrice,
      ) ??
      tierPrice;
}

/// Re-applies MRP-derived unit price and line MRP when batch/qty/tier changes.
SaleLineItem repriceSaleLineForMrpRules({
  required SaleLineItem line,
  required SaleItemOption catalog,
  required bool calculateSalePriceFromMrpDisc,
  required bool useMrpForBatchTracking,
  required bool itemWholesaleSettingEnabled,
  required bool invoiceWholesaleToggle,
  required String? partyPriceTier,
}) {
  if (line.priceManuallyOverridden) return line;
  if (!calculateSalePriceFromMrpDisc && !useMrpForBatchTracking) return line;

  final mrp = resolveLineEffectiveMrp(
    catalog: catalog,
    batchNo: line.batchNo,
    useMrpForBatchTracking: useMrpForBatchTracking,
    fallbackMrp: line.mrp,
  );

  if (!calculateSalePriceFromMrpDisc) {
    if ((line.mrp - mrp).abs() < 0.0001) return line;
    return line.copyWith(mrp: mrp > 0 ? mrp : line.mrp);
  }

  final price = resolveCatalogLineUnitPrice(
    catalog: catalog,
    batchNo: line.batchNo,
    calculateSalePriceFromMrpDisc: calculateSalePriceFromMrpDisc,
    useMrpForBatchTracking: useMrpForBatchTracking,
    itemWholesaleSettingEnabled: itemWholesaleSettingEnabled,
    invoiceWholesaleToggle: invoiceWholesaleToggle,
    partyPriceTier: partyPriceTier,
    qty: line.qty,
  );

  final samePrice =
      (line.pricePerUnit - price).abs() < 0.0001 &&
      (line.mrp - mrp).abs() < 0.0001 &&
      line.catalogUnitPrice == price;

  if (samePrice) return line;

  return line.copyWith(
    pricePerUnit: price,
    catalogUnitPrice: price,
    mrp: mrp > 0 ? mrp : line.mrp,
    priceManuallyOverridden: false,
  );
}
