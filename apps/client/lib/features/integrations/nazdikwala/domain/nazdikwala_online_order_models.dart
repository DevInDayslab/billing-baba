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
    if (status == 'pending') return true;
    return nwOrderStatus == 'PENDING_VENDOR_ACCEPTANCE';
  }

  bool get isActiveInStore {
    if (awaitsVendorAcceptance) return true;
    if (status == 'accepted') {
      const inFlight = {'CONFIRMED', 'PACKING', 'OUT_FOR_DELIVERY'};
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
}