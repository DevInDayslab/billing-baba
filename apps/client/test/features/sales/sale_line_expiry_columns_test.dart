import 'package:billing_baba/features/sales/models/sale_line_item_columns.dart';
import 'package:flutter_test/flutter_test.dart';

SaleLineItemColumnVisibility _apply({
  required bool expiry,
  bool batchTracking = false,
  SaleLineItemColumnVisibility? from,
}) {
  return (from ?? SaleLineItemColumnVisibility.defaults).applyItemSettings(
    itemWiseTax: true,
    itemWiseDiscount: true,
    allowsTransactionTaxes: true,
    serialTrackingEnabled: false,
    batchTrackingEnabled: batchTracking,
    expiryTrackingEnabled: expiry,
  );
}

void main() {
  test('expiry tracking on forces batch and expiry columns visible', () {
    final v = _apply(expiry: true);
    expect(v.isVisible(SaleLineItemColumn.batch), isTrue);
    expect(v.isVisible(SaleLineItemColumn.expDate), isTrue);
  });

  test('expiry off and batch tracking off removes them again', () {
    final on = _apply(expiry: true);
    final off = _apply(expiry: false, from: on);
    expect(off.isVisible(SaleLineItemColumn.batch), isFalse);
    expect(off.isVisible(SaleLineItemColumn.expDate), isFalse);
  });

  test('expiry on does not add model, size or mfg date', () {
    final v = _apply(expiry: true);
    expect(v.isVisible(SaleLineItemColumn.model), isFalse);
    expect(v.isVisible(SaleLineItemColumn.size), isFalse);
    expect(v.isVisible(SaleLineItemColumn.mfgDate), isFalse);
  });

  test('item-level batch tracking alone keeps the saved choice', () {
    final saved = SaleLineItemColumnVisibility.decode('batch');
    final v = _apply(expiry: false, batchTracking: true, from: saved);
    expect(v.isVisible(SaleLineItemColumn.batch), isTrue);
  });
}
