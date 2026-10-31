import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';

/// Controls how [saleLineTax] / [saleLineAmount] are computed for invoice lines.
class SaleLineTaxOptions {
  const SaleLineTaxOptions({this.calculateTaxBasedOnMrp = false});

  final bool calculateTaxBasedOnMrp;

  static const standard = SaleLineTaxOptions();
}

double saleLineDiscountedUnitPrice(SaleLineItem line) =>
    line.pricePerUnit * (1 - line.discountPercent / 100);

double saleLineSubtotal(
  SaleLineItem line, {
  SaleLineTaxOptions options = SaleLineTaxOptions.standard,
}) {
  final base = line.qty * saleLineDiscountedUnitPrice(line);
  if (line.priceIsTaxInclusive && line.taxPercent > 0) {
    return base / (1 + line.taxPercent / 100);
  }
  return base;
}

/// GST on printed MRP (inclusive extraction), per item settings / Rule 31D style.
double _taxOnMrpAmount(SaleLineItem line) {
  final rate = line.taxPercent;
  if (rate <= 0 || line.mrp <= 0) return 0;
  return line.qty * line.mrp * rate / (100 + rate);
}

double saleLineTax(
  SaleLineItem line, {
  SaleLineTaxOptions options = SaleLineTaxOptions.standard,
}) {
  if (line.taxPercent <= 0) return 0;

  if (options.calculateTaxBasedOnMrp && line.mrp > 0) {
    return _taxOnMrpAmount(line);
  }

  if (line.priceIsTaxInclusive) {
    return saleLineSubtotal(line, options: options) * (line.taxPercent / 100);
  }
  return line.qty * saleLineDiscountedUnitPrice(line) * (line.taxPercent / 100);
}

double saleLineAmount(
  SaleLineItem line, {
  SaleLineTaxOptions options = SaleLineTaxOptions.standard,
}) {
  if (options.calculateTaxBasedOnMrp &&
      line.mrp > 0 &&
      line.taxPercent > 0 &&
      line.priceIsTaxInclusive) {
    return line.qty * saleLineDiscountedUnitPrice(line);
  }
  return saleLineSubtotal(line, options: options) +
      saleLineTax(line, options: options);
}
