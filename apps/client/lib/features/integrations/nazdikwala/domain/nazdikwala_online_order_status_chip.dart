import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:flutter/material.dart';

/// Visual chip for a marketplace order — aligned with Nazdikwala vendor order tags.
class NazdikwalaOnlineOrderStatusChipData {
  const NazdikwalaOnlineOrderStatusChipData({
    required this.label,
    required this.accent,
    required this.background,
  });

  final String label;
  final Color accent;
  final Color background;
}

// Nazdikwala vendor-app token equivalents (orders list chips).
const _pendingAccent = Color(0xFFFF6A2B);
const _pendingBg = Color(0xFFFFF1E8);
const _acceptedAccent = Color(0xFF0E1C36);
const _acceptedBg = Color(0xFFEEF1F7);
const _preparingAccent = Color(0xFF2563EB);
const _preparingBg = Color(0xFFEFF6FF);
const _deliveredAccent = Color(0xFF16A34A);
const _deliveredBg = Color(0xFFECFDF5);
const _terminalAccent = Color(0xFF6B7280);
const _terminalBg = Color(0xFFF3F4F6);

NazdikwalaOnlineOrderStatusChipData resolveNazdikwalaOnlineOrderStatusChip(
  NazdikwalaOnlineOrder order,
) {
  if (order.isAcceptanceExpired) {
    return _terminal('EXPIRED');
  }
  final nwRaw = order.orderPayload?['order_status'];
  final nwStatus = nwRaw?.toString().trim().toUpperCase();
  if (nwStatus != null && nwStatus.isNotEmpty) {
    final fromNw = _chipFromNazdikwalaStatus(nwStatus);
    if (fromNw != null) return fromNw;
  }
  return _chipFromBillingBabaStatus(order.status);
}

NazdikwalaOnlineOrderStatusChipData? _chipFromNazdikwalaStatus(String nw) {
  return switch (nw) {
    'PENDING_VENDOR_ACCEPTANCE' => _pending(),
    'EXPIRED' => _terminal('EXPIRED'),
    'CANCELLED' => _terminal('CANCELLED'),
    'REJECTED' => _terminal('REJECTED'),
    'DISPUTED' => const NazdikwalaOnlineOrderStatusChipData(
      label: 'PAYMENT DISPUTED',
      accent: Color(0xFFDC2626),
      background: Color(0xFFFEF2F2),
    ),
    'CONFIRMED' => _accepted(),
    'PACKING' => const NazdikwalaOnlineOrderStatusChipData(
      label: 'PREPARING',
      accent: _preparingAccent,
      background: _preparingBg,
    ),
    'READY_FOR_PICKUP' => const NazdikwalaOnlineOrderStatusChipData(
      label: 'READY FOR PICKUP',
      accent: Color(0xFFD97706),
      background: Color(0xFFFFF7ED),
    ),
    'OUT_FOR_DELIVERY' => const NazdikwalaOnlineOrderStatusChipData(
      label: 'OUT FOR DELIVERY',
      accent: _deliveredAccent,
      background: _deliveredBg,
    ),
    'DELIVERED' || 'PICKED_UP' => const NazdikwalaOnlineOrderStatusChipData(
      label: 'DELIVERED',
      accent: _deliveredAccent,
      background: _deliveredBg,
    ),
    'COMPLETED' => const NazdikwalaOnlineOrderStatusChipData(
      label: 'COMPLETED',
      accent: _deliveredAccent,
      background: _deliveredBg,
    ),
    _ => null,
  };
}

NazdikwalaOnlineOrderStatusChipData _chipFromBillingBabaStatus(String status) {
  return switch (status) {
    'pending' => _pending(),
    'accepted' => _accepted(),
    'rejected' => _terminal('DECLINED'),
    'completed' ||
    'finalized' ||
    'invoiced' => const NazdikwalaOnlineOrderStatusChipData(
      label: 'INVOICED',
      accent: _deliveredAccent,
      background: _deliveredBg,
    ),
    _ => _terminal(status.toUpperCase()),
  };
}

NazdikwalaOnlineOrderStatusChipData _pending() {
  return const NazdikwalaOnlineOrderStatusChipData(
    label: 'PENDING',
    accent: _pendingAccent,
    background: _pendingBg,
  );
}

NazdikwalaOnlineOrderStatusChipData _accepted() {
  return const NazdikwalaOnlineOrderStatusChipData(
    label: 'ACCEPTED',
    accent: _acceptedAccent,
    background: _acceptedBg,
  );
}

NazdikwalaOnlineOrderStatusChipData _terminal(String label) {
  return NazdikwalaOnlineOrderStatusChipData(
    label: label,
    accent: _terminalAccent,
    background: _terminalBg,
  );
}
