import 'package:billing_baba/features/print/models/printable_line_item.dart';

/// The figures the BillingBaba bills derive from a saved line. Works for
/// tax-inclusive and tax-exclusive prices: tax is taken from the stored
/// amounts, and the pre-tax rate is worked back from the line total.
class BillLine {
  BillLine(this.item)
    : quantity = _num(item.line.quantity),
      cgst = _num(item.line.cgstAmount),
      sgst = _num(item.line.sgstAmount),
      igst = _num(item.line.igstAmount),
      total = _num(item.line.lineTotal),
      taxRate = _num(item.line.taxRate),
      unitPrice = _num(item.line.unitPrice),
      discount = _num(item.line.discountAmount);

  final PrintableLineItem item;
  final double quantity;
  final double cgst;
  final double sgst;
  final double igst;
  final double total;
  final double taxRate;
  final double unitPrice;
  final double discount;

  double get tax => cgst + sgst + igst;
  double get taxable => total - tax;

  /// Quantity × price, before discount.
  double get gross => quantity * unitPrice;

  double get discountPercent =>
      gross > 0 ? (discount / gross * 100).clamp(0, 100).toDouble() : 0;

  /// Price of one unit before tax and discount.
  double get preTaxRate {
    final net = quantity * (1 - discountPercent / 100);
    return net > 0 ? taxable / net : unitPrice;
  }

  /// Whether tax was added on top of the price (not already inside it).
  bool get taxOnTop => tax > 0 && (total - (gross - discount)).abs() > 0.5;

  /// MRP of one unit, when the item has one.
  double? get mrp {
    for (final v in [
      item.item?.mrp,
      item.line.marketPrice,
      item.item?.marketPrice,
    ]) {
      final n = _num(v);
      if (n > 0) return n;
    }
    return null;
  }

  /// The item's barcode, the nearest thing to a product code.
  String? get code {
    final v = item.item?.barcode?.trim();
    return v == null || v.isEmpty ? null : v;
  }

  static double _num(String? v) => double.tryParse(v ?? '') ?? 0;
}

/// One row of the HSN/SAC (or per-rate) tax summary.
class BillTaxRow {
  BillTaxRow(this.hsn, this.rate);

  final String hsn;
  final double rate;
  double taxable = 0;
  double cgst = 0;
  double sgst = 0;
  double igst = 0;

  double get tax => cgst + sgst + igst;
}

abstract final class BillMath {
  static List<BillLine> lines(List<PrintableLineItem> items) => [
    for (final item in items) BillLine(item),
  ];

  /// Taxed lines grouped by HSN and rate; with [byHsn] false, by rate only.
  static List<BillTaxRow> taxRows(List<BillLine> lines, {bool byHsn = true}) {
    final rows = <(String, double), BillTaxRow>{};
    for (final line in lines) {
      if (line.tax <= 0) continue;
      final hsn = byHsn ? (line.item.hsnCode?.trim() ?? '') : '';
      final row = rows.putIfAbsent(
        (hsn, line.taxRate),
        () => BillTaxRow(hsn, line.taxRate),
      );
      row
        ..taxable += line.taxable
        ..cgst += line.cgst
        ..sgst += line.sgst
        ..igst += line.igst;
    }
    return rows.values.toList();
  }

  /// Characters 3–12 of a GSTIN are the holder's PAN.
  static String? panFromGstin(String? gstin) {
    final v = gstin?.trim() ?? '';
    return v.length == 15 ? v.substring(2, 12).toUpperCase() : null;
  }

  /// "9", "2.5", "0.25".
  static String percent(double v) => v == v.roundToDouble()
      ? v.toInt().toString()
      : v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}
