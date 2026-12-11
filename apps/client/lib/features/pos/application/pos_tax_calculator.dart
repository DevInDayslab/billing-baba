import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/shared/tax/gst_supply.dart';

/// True when the selected customer's state differs from the business's state.
/// Walk-in, unknown or state-less customers are treated as intra-state.
bool isPosSaleInterState({
  required String? businessState,
  required String? partyId,
  required Iterable<PartyModel> parties,
}) {
  if (partyId == null || partyId.isEmpty) return false;
  final party = parties.where((p) => p.id == partyId).firstOrNull;
  return isInterStateSupply(
    businessState: businessState,
    placeOfSupply: party?.state,
  );
}

/// What decides tax on a POS bill, resolved from settings and the customer.
class PosTaxSettings {
  const PosTaxSettings({
    this.gstEnabled = true,
    this.isInterState = false,
    this.overridePercent,
    this.forceIgst = false,
  });

  /// Off when GST is disabled (or composite scheme): no tax is charged.
  final bool gstEnabled;

  /// Place of supply is outside the business's state: IGST, not CGST + SGST.
  final bool isInterState;

  /// Bill-level rate chosen by the cashier; null means each item's own rate.
  final double? overridePercent;

  /// An explicit "IGST @ x%" bill option.
  final bool forceIgst;

  bool get usesIgst => isInterState || forceIgst;
}

/// Tax on one cart line after its share of the bill discount.
class PosLineTax {
  const PosLineTax({
    required this.ratePercent,
    required this.taxable,
    required this.tax,
  });

  final double ratePercent;

  /// Value before tax.
  final double taxable;
  final double tax;
}

class PosCartTax {
  const PosCartTax({
    required this.lines,
    required this.usesIgst,
  });

  static const empty = PosCartTax(lines: [], usesIgst: false);

  final List<PosLineTax> lines;
  final bool usesIgst;

  double get taxable => lines.fold(0, (sum, line) => sum + line.taxable);

  double get totalTax => lines.fold(0, (sum, line) => sum + line.tax);

  double get igst => usesIgst ? totalTax : 0;

  double get cgst => usesIgst ? 0 : totalTax / 2;

  double get sgst => usesIgst ? 0 : totalTax / 2;
}

/// Line-wise GST for a POS cart, honouring each item's rate and whether its
/// price already includes tax.
PosCartTax computePosCartTax({
  required List<CartItem> items,
  required double billDiscountAmount,
  required PosTaxSettings settings,
}) {
  if (items.isEmpty) return PosCartTax.empty;

  final beforeBillDiscount = items.fold<double>(
    0,
    (sum, item) => sum + item.lineTotal,
  );

  final lines = <PosLineTax>[];
  for (final item in items) {
    final share = beforeBillDiscount > 0
        ? item.lineTotal / beforeBillDiscount * billDiscountAmount
        : 0.0;
    final value = item.lineTotal - share;
    final rate = posLineTaxPercent(item, settings);

    if (rate <= 0) {
      lines.add(PosLineTax(ratePercent: 0, taxable: value, tax: 0));
    } else if (item.priceIsTaxInclusive) {
      final taxable = value / (1 + rate / 100);
      lines.add(
        PosLineTax(ratePercent: rate, taxable: taxable, tax: value - taxable),
      );
    } else {
      lines.add(
        PosLineTax(ratePercent: rate, taxable: value, tax: value * rate / 100),
      );
    }
  }

  return PosCartTax(lines: lines, usesIgst: settings.usesIgst);
}

/// GST % that applies to [item] under [settings].
double posLineTaxPercent(CartItem item, PosTaxSettings settings) {
  if (!settings.gstEnabled) return 0;
  return settings.overridePercent ?? item.taxPercent;
}

/// Whether a saved document line's unit price already included its tax,
/// read from its amounts: an inclusive line totals price × qty − discount.
bool? inferSavedLineTaxInclusive(SalesDocumentLineDto line) {
  final rate = double.tryParse(line.taxRate) ?? 0;
  if (rate <= 0) return null;
  final qty = double.tryParse(line.quantity) ?? 0;
  final price = double.tryParse(line.unitPrice) ?? 0;
  final discount = double.tryParse(line.discountAmount) ?? 0;
  final total = double.tryParse(line.lineTotal);
  if (total == null || qty <= 0) return null;
  final net = qty * price - discount;
  if ((total - net).abs() <= 0.02) return true;
  if ((total - net * (1 + rate / 100)).abs() <= 0.02) return false;
  return null;
}
