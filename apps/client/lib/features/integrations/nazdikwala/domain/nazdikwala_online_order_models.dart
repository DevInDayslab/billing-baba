String nazdikwalaPaymentModeLabel(String mode) {
  return switch (mode.toUpperCase()) {
    'DIRECT_UPI' => 'UPI',
    'COD' => 'Cash on delivery',
    '' => '—',
    _ => mode.replaceAll('_', ' '),
  };
}

String nazdikwalaPaymentStatusLabel(String status) {
  return switch (status.toUpperCase()) {
    'PENDING' => 'Pending',
    'VENDOR_PAYMENT_CONFIRMED' || 'VENDOR_CONFIRMED' => 'Payment confirmed',
    'CUSTOMER_MARKED_PAID' => 'Customer marked paid',
    'CAPTURED' => 'Paid',
    'REFUNDED' => 'Refunded',
    'DISPUTED' => 'Disputed',
    '' => '—',
    _ => status.replaceAll('_', ' '),
  };
}

class NazdikwalaOnlineOrderLineItem {
  const NazdikwalaOnlineOrderLineItem({
    required this.name,
    required this.quantity,
    required this.displayUnitPrice,
    this.quantityLabel,
  });

  final String name;
  final int quantity;
  final String displayUnitPrice;
  final String? quantityLabel;
}

/// A rider the shop has used before.
class NazdikwalaDeliveryContact {
  const NazdikwalaDeliveryContact({required this.name, required this.phone});

  final String name;
  final String phone;
}

class NazdikwalaOnlineOrder {
  const NazdikwalaOnlineOrder({
    required this.id,
    required this.externalOrderId,
    required this.status,
    required this.totalAmount,
    required this.receivedAt,
    this.orderPayload,
  });

  final String id;
  final String externalOrderId;
  final String status;
  final String totalAmount;
  final DateTime receivedAt;
  final Map<String, dynamic>? orderPayload;

  factory NazdikwalaOnlineOrder.fromJson(Map<String, dynamic> json) {
    return NazdikwalaOnlineOrder(
      id: json['id'] as String,
      externalOrderId: json['external_order_id'] as String,
      status: json['status'] as String,
      totalAmount: json['total_amount'] as String? ?? '0',
      receivedAt: DateTime.parse(json['received_at'] as String),
      orderPayload: json['order_payload'] as Map<String, dynamic>?,
    );
  }

  String get displayOrderNumber {
    final payload = orderPayload ?? const {};
    final fromPayload = payload['order_number']?.toString().trim();
    if (fromPayload != null && fromPayload.isNotEmpty) {
      return fromPayload;
    }
    return externalOrderId;
  }

  String get displayCustomerName {
    final payload = orderPayload ?? const {};
    final customer = payload['customer_snapshot'];
    if (customer is Map) {
      final name = customer['name']?.toString().trim();
      if (name != null && name.isNotEmpty) return name;
    }
    return 'Customer';
  }

  String get displayCustomerPhone {
    final payload = orderPayload ?? const {};
    final customer = payload['customer_snapshot'];
    if (customer is Map) {
      final phone = customer['phone']?.toString().trim();
      if (phone != null && phone.isNotEmpty) return phone;
    }
    return '—';
  }

  String get displayPaymentSummary {
    final mode = nazdikwalaPaymentModeLabel(paymentMode);
    final status = nazdikwalaPaymentStatusLabel(paymentStatus);
    if (mode == '—' && status == '—') return '—';
    if (status == '—') return mode;
    if (mode == '—') return status;
    return '$mode — $status';
  }

  String get displayPaymentTableCell => paymentStatus.isEmpty
      ? (paymentMode.isEmpty ? '—' : paymentMode.replaceAll('_', ' '))
      : paymentStatus.replaceAll('_', ' ');

  String get displayFulfillmentModeLabel {
    return switch (fulfillmentType) {
      'SELF_PICKUP' => 'Self pickup',
      'PARTNER_DELIVERY' => 'Partner delivery',
      'VENDOR_DELIVERY' || 'MERCHANT_DELIVERY' => 'Merchant delivery',
      _ => fulfillmentType.replaceAll('_', ' '),
    };
  }

  String formatMinorAmount(Object? minorRaw) {
    final minor = int.tryParse(minorRaw?.toString() ?? '') ?? 0;
    return '₹${(minor / 100).toStringAsFixed(2)}';
  }

  Map<String, dynamic> get _totals {
    final totals = orderPayload?['totals'];
    if (totals is Map<String, dynamic>) return totals;
    if (totals is Map) return Map<String, dynamic>.from(totals);
    return const {};
  }

  String get displayTaxAmount => formatMinorAmount(_totals['tax_minor']);

  String get displayDeliveryFeeAmount =>
      formatMinorAmount(_totals['delivery_fee_minor']);

  int get lineItemCount {
    final payload = orderPayload ?? const {};
    final lines = payload['lines'];
    if (lines is List) return lines.length;
    return 0;
  }

  String get displayTotalAmount {
    final amount = double.tryParse(totalAmount);
    if (amount == null) return '₹$totalAmount';
    return '₹${amount.toStringAsFixed(2)}';
  }

  String get displaySubtitle {
    final items = lineItemCount;
    final itemLabel = items == 1 ? 'Item' : 'Items';
    return '${displayCustomerName} placed an order · $items $itemLabel · $displayTotalAmount';
  }

  bool get isPendingVendorDecision => status == 'pending';

  String? get nwOrderStatus => orderPayload?['order_status']?.toString();

  String get fulfillmentType =>
      orderPayload?['fulfillment_type']?.toString() ?? 'MERCHANT_DELIVERY';

  String get paymentMode => orderPayload?['payment_mode']?.toString() ?? '';

  String get paymentStatus => orderPayload?['payment_status']?.toString() ?? '';

  bool get needsPreparation => orderPayload?['needs_preparation'] == true;

  String? get platformDeliveryStatus =>
      orderPayload?['platform_delivery_status']?.toString();

  bool get awaitsVendorAcceptance {
    if (isAcceptanceExpired) return false;
    if (status == 'pending') return true;
    return nwOrderStatus == 'PENDING_VENDOR_ACCEPTANCE';
  }

  DateTime? get acceptanceExpiresAt {
    final raw = orderPayload?['expires_at']?.toString().trim();
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  bool get isAcceptanceExpired {
    final nw = (nwOrderStatus ?? '').toUpperCase();
    if (nw == 'EXPIRED') return true;
    if (status == 'pending' || nw == 'PENDING_VENDOR_ACCEPTANCE') {
      final expiresAt = acceptanceExpiresAt;
      if (expiresAt != null) {
        return DateTime.now().toUtc().isAfter(expiresAt.toUtc());
      }
    }
    return false;
  }

  String get riderName => _text(orderPayload?['rider_name']);

  String get riderPhone => _text(orderPayload?['rider_phone']);

  String get customerNotes => _text(orderPayload?['customer_notes']);

  String get customerAddress {
    final customer = orderPayload?['customer_snapshot'];
    return customer is Map ? _text(customer['address']) : '';
  }

  /// Why the next fulfilment step is unavailable, as told by Nazdik Wala.
  String get fulfillmentBlockedReason =>
      _text(orderPayload?['fulfillment_blocked_reason']);

  bool get hasPaymentScreenshot {
    final claim = orderPayload?['payment_confirmation'];
    return claim is Map && claim['has_screenshot'] == true;
  }

  String get paymentClaimedAt {
    final claim = orderPayload?['payment_confirmation'];
    return claim is Map ? _text(claim['claimed_at']) : '';
  }

  bool get hasPendingRefund {
    final refunds = orderPayload?['refunds'];
    return refunds is List &&
        refunds.any((r) => r is Map && r['status'] == 'PENDING');
  }

  static String _text(Object? value) => value?.toString().trim() ?? '';

  bool get isActiveInStore {
    if (awaitsVendorAcceptance) return true;
    // A refund the shop still owes keeps the order in view.
    if (hasPendingRefund) return true;
    if (status == 'accepted') {
      const inFlight = {
        'CONFIRMED',
        'PACKING',
        'OUT_FOR_DELIVERY',
        'DISPUTED',
      };
      final nw = nwOrderStatus ?? '';
      if (inFlight.contains(nw)) return true;
    }
    return false;
  }

  bool get canCreateInvoice {
    if (status != 'accepted') return false;
    final nw = nwOrderStatus ?? '';
    if (nw == 'DELIVERED' || nw == 'COMPLETED') return true;
    if (nw.isEmpty) return true;
    return false;
  }

  List<String> get lineItemLabels {
    final lines = orderPayload?['lines'];
    if (lines is! List) return const [];
    return [
      for (final line in lines)
        if (line is Map)
          '${line['quantity'] ?? 1}× ${line['product_name_snapshot'] ?? 'Item'}',
    ];
  }

  List<NazdikwalaOnlineOrderLineItem> get lineItems {
    final lines = orderPayload?['lines'];
    if (lines is! List) return const [];
    return [
      for (final line in lines)
        if (line is Map)
          NazdikwalaOnlineOrderLineItem(
            name: line['product_name_snapshot']?.toString() ?? 'Item',
            quantity: (line['quantity'] as num?)?.toInt() ?? 1,
            displayUnitPrice: formatMinorAmount(line['unit_price_minor']),
            quantityLabel: line['quantity_label']?.toString(),
          ),
    ];
  }
}
