class RecycleBinItem {
  const RecycleBinItem({
    required this.entityType,
    required this.entityId,
    required this.label,
    this.subtype,
    this.partyName,
    this.amount,
    this.transactionDate,
    required this.deletedAt,
    required this.daysRemaining,
  });

  /// Must match the server's `RECYCLE_BIN_RETENTION_DAYS`.
  static const retentionDays = 90;

  final String entityType;
  final String entityId;
  final String label;

  /// Specific kind within [entityType], e.g. `tax_invoice` or `received`.
  final String? subtype;
  final String? partyName;
  final String? amount;
  final String? transactionDate;
  final DateTime deletedAt;
  final int daysRemaining;

  /// `entityType:entityId`, unique across the bin.
  String get key => '$entityType:$entityId';

  /// Whole days left before the item is permanently removed (rounded up, like
  /// the server).
  static int daysLeft(DateTime deletedAt, DateTime now) {
    final expiresAt = deletedAt.add(const Duration(days: retentionDays));
    final remaining = expiresAt.difference(now);
    if (remaining.isNegative) return 0;
    return (remaining.inSeconds / Duration.secondsPerDay).ceil();
  }

  /// Human readable kind of transaction, e.g. "Tax Invoice" or "Payment In".
  String get typeLabel {
    switch (entityType) {
      case 'sales_document':
        return switch (subtype) {
          'tax_invoice' => 'Tax Invoice',
          'bill_of_supply' => 'Bill of Supply',
          'normal_invoice' => 'Sale Invoice',
          'pos' => 'POS Sale',
          'estimate' => 'Estimate',
          'sale_order' => 'Sale Order',
          'delivery_challan' => 'Delivery Challan',
          'sales_return' => 'Sale Return',
          _ => 'Sale',
        };
      case 'purchase_document':
        return switch (subtype) {
          'purchase_bill' => 'Purchase Bill',
          'purchase_order' => 'Purchase Order',
          'purchase_return' => 'Purchase Return',
          _ => 'Purchase',
        };
      case 'payment':
        return switch (subtype) {
          'received' => 'Payment In',
          'paid' => 'Payment Out',
          _ => 'Payment',
        };
      case 'expense':
        return 'Expense';
      case 'other_income':
        return 'Other Income';
      case 'loan_transaction':
        return switch (subtype) {
          'increase' => 'Loan Increase',
          'repayment' => 'Loan Repayment',
          'charges' => 'Loan Charges',
          _ => 'Loan Transaction',
        };
      default:
        return entityType;
    }
  }

  /// Title for the row: the document number / description, or the type name
  /// when the stored label is just a raw type code.
  String get displayTitle {
    final trimmed = label.trim();
    if (trimmed.isEmpty || trimmed == subtype || trimmed.contains('_')) {
      return typeLabel;
    }
    return trimmed;
  }

  factory RecycleBinItem.fromJson(Map<String, dynamic> json) {
    return RecycleBinItem(
      entityType: json['entity_type'] as String,
      entityId: json['entity_id'] as String,
      label: json['label'] as String? ?? '',
      subtype: json['subtype'] as String?,
      partyName: json['party_name'] as String?,
      amount: json['amount']?.toString(),
      transactionDate: json['transaction_date'] as String?,
      deletedAt: DateTime.parse(json['deleted_at'] as String),
      daysRemaining: (json['days_remaining'] as num?)?.toInt() ?? 0,
    );
  }
}
