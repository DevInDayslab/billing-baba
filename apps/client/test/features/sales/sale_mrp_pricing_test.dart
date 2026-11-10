import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/opening_stock_batch_row.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:billing_baba/features/sales/utils/sale_mrp_pricing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const catalog = SaleItemOption(
    id: '1',
    name: 'Curd',
    salePrice: 35,
    purchasePrice: 28,
    mfgCost: 28,
    stock: 10,
    mrp: 40,
    mrpSaleDiscount: 10,
    mrpSaleDiscountKind: PriceDiscountKind.percentage,
  );

  test('derive sale price from MRP minus percentage discount', () {
    final price = resolveCatalogLineUnitPrice(
      catalog: catalog,
      batchNo: '',
      calculateSalePriceFromMrpDisc: true,
      useMrpForBatchTracking: false,
      itemWholesaleSettingEnabled: false,
      invoiceWholesaleToggle: false,
      partyPriceTier: null,
      qty: 1,
    );
    expect(price, 36);
  });

  test('batch MRP overrides item MRP for pricing', () {
    final withBatch = SaleItemOption(
      id: catalog.id,
      name: catalog.name,
      salePrice: catalog.salePrice,
      purchasePrice: catalog.purchasePrice,
      mfgCost: catalog.mfgCost,
      stock: catalog.stock,
      mrp: catalog.mrp,
      mrpSaleDiscount: catalog.mrpSaleDiscount,
      mrpSaleDiscountKind: catalog.mrpSaleDiscountKind,
      openingStockBatches: const [
        OpeningStockBatchRow(id: 'b1', batchNo: 'A1', mrp: 50, openingQty: 5),
      ],
    );
    final price = resolveCatalogLineUnitPrice(
      catalog: withBatch,
      batchNo: 'A1',
      calculateSalePriceFromMrpDisc: true,
      useMrpForBatchTracking: true,
      itemWholesaleSettingEnabled: false,
      invoiceWholesaleToggle: false,
      partyPriceTier: null,
      qty: 1,
    );
    expect(price, 45);
  });
}
