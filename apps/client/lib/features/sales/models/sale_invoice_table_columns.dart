import 'package:billing_baba/features/sales/application/sale_transaction_features.dart';

/// Optional columns on the Sale Invoices transactions table.
enum SaleInvoiceTableColumn {
  date,
  invoiceNo,
  partyName,
  transactionType,
  paymentType,
  amount,
  loyalty,
  balance,
  dueDate,
  status,
  actions;

  bool get isRequired => this == SaleInvoiceTableColumn.actions;

  String get label => switch (this) {
    SaleInvoiceTableColumn.date => 'Date',
    SaleInvoiceTableColumn.invoiceNo => 'Invoice no',
    SaleInvoiceTableColumn.partyName => 'Party name',
    SaleInvoiceTableColumn.transactionType => 'Transaction',
    SaleInvoiceTableColumn.paymentType => 'Payment type',
    SaleInvoiceTableColumn.amount => 'Amount',
    SaleInvoiceTableColumn.loyalty => 'Loyalty redeemed',
    SaleInvoiceTableColumn.balance => 'Balance',
    SaleInvoiceTableColumn.dueDate => 'Due date',
    SaleInvoiceTableColumn.status => 'Status',
    SaleInvoiceTableColumn.actions => 'Actions',
  };

  String get storageKey => name;
}

class SaleInvoiceTableColumnVisibility {
  const SaleInvoiceTableColumnVisibility(this._visible);

  static const defaults = SaleInvoiceTableColumnVisibility({
    SaleInvoiceTableColumn.date,
    SaleInvoiceTableColumn.invoiceNo,
    SaleInvoiceTableColumn.partyName,
    SaleInvoiceTableColumn.transactionType,
    SaleInvoiceTableColumn.paymentType,
    SaleInvoiceTableColumn.amount,
    SaleInvoiceTableColumn.loyalty,
    SaleInvoiceTableColumn.balance,
    SaleInvoiceTableColumn.dueDate,
    SaleInvoiceTableColumn.status,
    SaleInvoiceTableColumn.actions,
  });

  final Set<SaleInvoiceTableColumn> _visible;

  bool isVisible(SaleInvoiceTableColumn column) => _visible.contains(column);

  SaleInvoiceTableColumnVisibility toggle(SaleInvoiceTableColumn column) {
    if (column.isRequired) return this;
    final next = Set<SaleInvoiceTableColumn>.from(_visible);
    if (next.contains(column)) {
      next.remove(column);
    } else {
      next.add(column);
    }
    next.add(SaleInvoiceTableColumn.actions);
    return SaleInvoiceTableColumnVisibility(next);
  }

  bool isShown(
    SaleInvoiceTableColumn column, {
    required SaleInvoiceTableColumnFlags featureFlags,
  }) {
    if (!isVisible(column)) return false;
    return switch (column) {
      SaleInvoiceTableColumn.balance => featureFlags.showBalance,
      SaleInvoiceTableColumn.dueDate => featureFlags.showDueDate,
      SaleInvoiceTableColumn.status => featureFlags.showStatus,
      _ => true,
    };
  }

  String encode() => _visible.map((c) => c.storageKey).join(',');

  static SaleInvoiceTableColumnVisibility decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return defaults;

    final parsed = <SaleInvoiceTableColumn>{};
    for (final part in raw.split(',')) {
      final key = part.trim();
      if (key.isEmpty) continue;
      for (final column in SaleInvoiceTableColumn.values) {
        if (column.storageKey == key) {
          parsed.add(column);
          break;
        }
      }
    }
    parsed.add(SaleInvoiceTableColumn.actions);
    return parsed.isEmpty ? defaults : SaleInvoiceTableColumnVisibility(parsed);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SaleInvoiceTableColumnVisibility &&
          _visible.length == other._visible.length &&
          _visible.containsAll(other._visible);

  @override
  int get hashCode => Object.hashAllUnordered(_visible);
}
