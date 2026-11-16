import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';

enum NazdikwalaFulfillmentStep {
  accepted,
  preparing,
  outForDelivery,
  delivered,
}

enum NazdikwalaFulfillmentMutationKind { toStatus, assignPlatformDelivery }

class NazdikwalaFulfillmentAction {
  const NazdikwalaFulfillmentAction({
    required this.label,
    required this.kind,
    this.toStatus,
    this.isPrimary = true,
  });

  final String label;
  final NazdikwalaFulfillmentMutationKind kind;
  final String? toStatus;
  final bool isPrimary;
}

const _terminalNwStatuses = {'EXPIRED', 'CANCELLED', 'REJECTED'};

NazdikwalaFulfillmentStep stepForNwStatus(String orderStatus) {
  switch (orderStatus) {
    case 'CONFIRMED':
    case 'PENDING_VENDOR_ACCEPTANCE':
      return NazdikwalaFulfillmentStep.accepted;
    case 'PACKING':
      return NazdikwalaFulfillmentStep.preparing;
    case 'OUT_FOR_DELIVERY':
      return NazdikwalaFulfillmentStep.outForDelivery;
    case 'DELIVERED':
    case 'COMPLETED':
      return NazdikwalaFulfillmentStep.delivered;
    default:
      return NazdikwalaFulfillmentStep.accepted;
  }
}

NazdikwalaFulfillmentStep? timelineCurrentStep(String orderStatus) {
  if (orderStatus == 'PENDING_VENDOR_ACCEPTANCE') return null;
  return stepForNwStatus(orderStatus);
}

bool _isPickup(String fulfillmentType) => fulfillmentType == 'SELF_PICKUP';

bool _isPaymentConfirmed(String paymentStatus) {
  return paymentStatus == 'VENDOR_PAYMENT_CONFIRMED' ||
      paymentStatus == 'VENDOR_CONFIRMED';
}

bool isPaymentBlockingFulfillment(NazdikwalaOnlineOrder order) {
  final nw = order.nwOrderStatus ?? '';
  if (nw == 'PENDING_VENDOR_ACCEPTANCE' || order.status == 'pending') {
    return false;
  }
  if (order.paymentMode != 'DIRECT_UPI') return false;
  return !_isPaymentConfirmed(order.paymentStatus);
}

bool canMarkReady(NazdikwalaOnlineOrder order) {
  final nw = order.nwOrderStatus ?? '';
  if (nw == 'PENDING_VENDOR_ACCEPTANCE' ||
      _terminalNwStatuses.contains(nw) ||
      isPaymentBlockingFulfillment(order)) {
    return false;
  }
  final step = stepForNwStatus(nw);
  if (_isPickup(order.fulfillmentType)) {
    return step == NazdikwalaFulfillmentStep.accepted;
  }
  if (!order.needsPreparation) return false;
  return step == NazdikwalaFulfillmentStep.accepted ||
      step == NazdikwalaFulfillmentStep.preparing;
}

String markReadyActionLabel(NazdikwalaOnlineOrder order) {
  final nw = order.nwOrderStatus ?? '';
  final step = stepForNwStatus(nw);
  if (step == NazdikwalaFulfillmentStep.accepted) {
    return order.needsPreparation ? 'Start preparing' : 'Ready for pickup';
  }
  if (step == NazdikwalaFulfillmentStep.preparing &&
      !_isPickup(order.fulfillmentType)) {
    return 'Ready for dispatch';
  }
  return order.needsPreparation ? 'Start preparing' : 'Ready for pickup';
}

String? markReadyTargetStatus(NazdikwalaOnlineOrder order) {
  final nw = order.nwOrderStatus ?? '';
  final step = stepForNwStatus(nw);
  if (step == NazdikwalaFulfillmentStep.accepted) return 'PACKING';
  if (step == NazdikwalaFulfillmentStep.preparing &&
      !_isPickup(order.fulfillmentType)) {
    return 'OUT_FOR_DELIVERY';
  }
  return null;
}

bool canMarkDispatch(NazdikwalaOnlineOrder order) {
  final nw = order.nwOrderStatus ?? '';
  if (nw == 'PENDING_VENDOR_ACCEPTANCE' ||
      _terminalNwStatuses.contains(nw) ||
      isPaymentBlockingFulfillment(order)) {
    return false;
  }
  final step = stepForNwStatus(nw);
  if (_isPickup(order.fulfillmentType)) {
    return step == NazdikwalaFulfillmentStep.preparing;
  }
  if (!order.needsPreparation &&
      step == NazdikwalaFulfillmentStep.accepted) {
    return true;
  }
  return step == NazdikwalaFulfillmentStep.outForDelivery;
}

String dispatchActionLabel(NazdikwalaOnlineOrder order) {
  if (_isPickup(order.fulfillmentType)) return 'Mark collected';
  final step = stepForNwStatus(order.nwOrderStatus ?? '');
  if (step == NazdikwalaFulfillmentStep.outForDelivery) {
    return 'Mark delivered';
  }
  return 'Mark out for delivery';
}

String dispatchTargetStatus(NazdikwalaOnlineOrder order) {
  final nw = order.nwOrderStatus ?? '';
  final step = stepForNwStatus(nw);
  if (_isPickup(order.fulfillmentType)) return 'DELIVERED';
  if (!order.needsPreparation &&
      step == NazdikwalaFulfillmentStep.accepted) {
    return 'OUT_FOR_DELIVERY';
  }
  return 'DELIVERED';
}

bool canAssignPlatformDelivery(NazdikwalaOnlineOrder order) {
  final nw = order.nwOrderStatus ?? '';
  if (_terminalNwStatuses.contains(nw) ||
      order.fulfillmentType != 'PARTNER_DELIVERY') {
    return false;
  }
  const ready = {'CONFIRMED', 'PACKING'};
  const openDelivery = {
    '',
    'PENDING_ASSIGNMENT',
    'FAILED',
    'REJECTED',
    'CANCELLED',
  };
  final platform = order.platformDeliveryStatus ?? '';
  return ready.contains(nw) && openDelivery.contains(platform);
}

String fulfillmentTypeLabel(String fulfillmentType) {
  switch (fulfillmentType) {
    case 'SELF_PICKUP':
      return 'Self pickup';
    case 'PARTNER_DELIVERY':
      return 'Partner delivery';
    default:
      return 'Store delivery';
  }
}

String stepVisualState(
  NazdikwalaFulfillmentStep step,
  NazdikwalaFulfillmentStep? current,
) {
  if (current == null) return 'upcoming';
  const order = [
    NazdikwalaFulfillmentStep.accepted,
    NazdikwalaFulfillmentStep.preparing,
    NazdikwalaFulfillmentStep.outForDelivery,
    NazdikwalaFulfillmentStep.delivered,
  ];
  final stepIndex = order.indexOf(step);
  final currentIndex = order.indexOf(current);
  if (stepIndex < currentIndex) return 'completed';
  if (stepIndex == currentIndex) {
    return step == NazdikwalaFulfillmentStep.delivered ? 'completed' : 'active';
  }
  return 'upcoming';
}

bool showPreparingStep(NazdikwalaOnlineOrder order) {
  return order.needsPreparation || _isPickup(order.fulfillmentType);
}

bool showOutForDeliveryStep(NazdikwalaOnlineOrder order) {
  return !_isPickup(order.fulfillmentType);
}

List<NazdikwalaFulfillmentAction> resolveFulfillmentActions(
  NazdikwalaOnlineOrder order,
) {
  if (order.status != 'accepted') return const [];

  final actions = <NazdikwalaFulfillmentAction>[];

  if (canAssignPlatformDelivery(order)) {
    actions.add(
      const NazdikwalaFulfillmentAction(
        label: 'Assign delivery partner',
        kind: NazdikwalaFulfillmentMutationKind.assignPlatformDelivery,
        isPrimary: false,
      ),
    );
  }

  final readyTarget = markReadyTargetStatus(order);
  if (canMarkReady(order) && readyTarget != null) {
    actions.add(
      NazdikwalaFulfillmentAction(
        label: markReadyActionLabel(order),
        kind: NazdikwalaFulfillmentMutationKind.toStatus,
        toStatus: readyTarget,
        isPrimary: actions.isEmpty,
      ),
    );
  }

  if (canMarkDispatch(order)) {
    actions.add(
      NazdikwalaFulfillmentAction(
        label: dispatchActionLabel(order),
        kind: NazdikwalaFulfillmentMutationKind.toStatus,
        toStatus: dispatchTargetStatus(order),
        isPrimary: actions.isEmpty,
      ),
    );
  }

  if (actions.length > 1) {
    final primaryIndex = actions.indexWhere((a) => a.isPrimary);
    if (primaryIndex < 0) {
      return [
        for (var i = 0; i < actions.length; i++)
          NazdikwalaFulfillmentAction(
            label: actions[i].label,
            kind: actions[i].kind,
            toStatus: actions[i].toStatus,
            isPrimary: i == actions.length - 1,
          ),
      ];
    }
  }

  return actions;
}