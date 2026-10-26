import 'dart:convert';

import 'package:billing_baba/features/pos/models/held_bill.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';

const _metaPrefix = 'bb-held:';

String encodeHeldBillNotes(HeldBill bill) {
  final payload = <String, dynamic>{
    'orderType': bill.orderType.name,
    if (bill.partyId != null) 'partyId': bill.partyId,
    if (bill.notes != null && bill.notes!.trim().isNotEmpty)
      'userNotes': bill.notes!.trim(),
  };
  return '$_metaPrefix${jsonEncode(payload)}';
}

HeldBill decodeHeldBillMeta({
  required HeldBill bill,
  String? storedNotes,
}) {
  final raw = storedNotes ?? bill.notes;
  if (raw == null || !raw.startsWith(_metaPrefix)) {
    return bill;
  }
  try {
    final json =
        jsonDecode(raw.substring(_metaPrefix.length)) as Map<String, dynamic>;
    return HeldBill(
      id: bill.id,
      items: bill.items,
      heldAt: bill.heldAt,
      payments: bill.payments,
      customerName: bill.customerName,
      notes: json['userNotes'] as String?,
      orderType: SaleScreenOrderType.fromStorageKey(
        json['orderType'] as String?,
      ),
      partyId: json['partyId'] as String?,
    );
  } catch (_) {
    return bill;
  }
}
