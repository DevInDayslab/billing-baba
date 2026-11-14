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
}