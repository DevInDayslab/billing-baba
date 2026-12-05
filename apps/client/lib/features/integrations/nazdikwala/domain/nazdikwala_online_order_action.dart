import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_fulfillment.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';

enum NazdikwalaOrderActionType {
  accept('accept'),
  reject('reject'),
  setStatus('set_status'),
  assignDeliveryPartner('assign_delivery_partner'),
  assignRider('assign_rider'),
  confirmPayment('confirm_payment'),
  denyPayment('deny_payment'),
  confirmRefund('confirm_refund');

  const NazdikwalaOrderActionType(this.wireName);

  final String wireName;

  bool get isDestructive => this == reject || this == denyPayment;
}

/// Something the shop may do with an order right now.
class NazdikwalaOrderAction {
  const NazdikwalaOrderAction({
    required this.type,
    required this.label,
    this.toStatus,
  });

  final NazdikwalaOrderActionType type;
  final String label;
  final String? toStatus;

  Map<String, dynamic> request({
    String? reason,
    String? riderName,
    String? riderPhone,
  }) {
    final trimmedReason = reason?.trim();
    return {
      'action': type.wireName,
      if (toStatus != null) 'to_status': toStatus,
      if (trimmedReason != null && trimmedReason.isNotEmpty)
        'reason': trimmedReason,
      if (riderName != null) 'rider_name': riderName.trim(),
      if (riderPhone != null) 'rider_phone': riderPhone.trim(),
    };
  }
}

/// The actions to offer for [order]. Nazdik Wala decides them; orders it has
/// not re-sent since it started doing so fall back to the local rules.
List<NazdikwalaOrderAction> nazdikwalaOrderActions(
  NazdikwalaOnlineOrder order,
) {
  final raw = order.orderPayload?['allowed_actions'];
  final actions = raw is List ? _parseActions(raw) : _legacyActions(order);
  if (!order.isAcceptanceExpired) return actions;
  // The snapshot may predate the end of the acceptance window.
  return actions
      .where(
        (a) =>
            a.type != NazdikwalaOrderActionType.accept &&
            a.type != NazdikwalaOrderActionType.reject,
      )
      .toList();
}

/// The one action to highlight: the next step forward, if there is one.
NazdikwalaOrderAction? primaryNazdikwalaOrderAction(
  List<NazdikwalaOrderAction> actions,
) {
  const priority = [
    NazdikwalaOrderActionType.accept,
    NazdikwalaOrderActionType.confirmPayment,
    NazdikwalaOrderActionType.setStatus,
    NazdikwalaOrderActionType.confirmRefund,
    NazdikwalaOrderActionType.assignDeliveryPartner,
  ];
  for (final type in priority) {
    for (final action in actions) {
      if (action.type == type) return action;
    }
  }
  return null;
}

List<NazdikwalaOrderAction> _parseActions(List<dynamic> raw) {
  final actions = <NazdikwalaOrderAction>[];
  for (final entry in raw) {
    if (entry is! Map) continue;
    final name = entry['action']?.toString();
    // Actions added by a newer server are skipped, not guessed at.
    for (final type in NazdikwalaOrderActionType.values) {
      if (type.wireName != name) continue;
      actions.add(
        NazdikwalaOrderAction(
          type: type,
          label: entry['label']?.toString() ?? type.wireName,
          toStatus: entry['to_status']?.toString(),
        ),
      );
    }
  }
  return actions;
}

List<NazdikwalaOrderAction> _legacyActions(NazdikwalaOnlineOrder order) {
  if (order.awaitsVendorAcceptance) {
    return const [
      NazdikwalaOrderAction(
        type: NazdikwalaOrderActionType.accept,
        label: 'Accept order',
      ),
      NazdikwalaOrderAction(
        type: NazdikwalaOrderActionType.reject,
        label: 'Reject order',
      ),
    ];
  }
  if (order.canCreateInvoice) return const [];
  return [
    for (final action in resolveFulfillmentActions(order))
      NazdikwalaOrderAction(
        type: action.kind == NazdikwalaFulfillmentMutationKind.toStatus
            ? NazdikwalaOrderActionType.setStatus
            : NazdikwalaOrderActionType.assignDeliveryPartner,
        label: action.label,
        toStatus: action.toStatus,
      ),
  ];
}
