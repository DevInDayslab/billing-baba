/// Bills and payments read from a Vyapar backup, for a full import that
/// brings the history across and not only today's balances.
library;

/// What kind of bill a Vyapar transaction is.
enum VyaparDocumentKind {
  sale('Sales invoices'),
  purchase('Purchase bills'),
  saleReturn('Sale returns'),
  purchaseReturn('Purchase returns');

  const VyaparDocumentKind(this.label);

  /// Plural, as shown in the import checklist.
  final String label;

  /// Bills that add stock (purchases, goods a customer returns).
  bool get addsStock => this == purchase || this == saleReturn;

  /// Bills the party owes us for (sales, goods we return to a supplier).
  bool get isReceivable => this == sale || this == purchaseReturn;

  /// Walk-in sales (and their returns) may have no customer; purchases
  /// always have a supplier.
  bool get allowsNoParty => this == sale || this == saleReturn;

  /// One bill, for messages.
  String get singular => switch (this) {
    sale => 'Sales invoice',
    purchase => 'Purchase bill',
    saleReturn => 'Sale return',
    purchaseReturn => 'Purchase return',
  };
}

/// One line of a Vyapar bill.
class VyaparDocumentLine {
  const VyaparDocumentLine({
    required this.itemName,
    required this.quantity,
    required this.unitPrice,
    required this.discountAmount,
    required this.taxPercent,
    this.freeQuantity = 0,
  });

  final String itemName;
  final double quantity;
  final double freeQuantity;

  /// Price per unit before tax and discount (Vyapar stores it that way even
  /// for bills entered with tax-inclusive prices).
  final double unitPrice;
  final double discountAmount;
  final double taxPercent;

  /// Discount as a percent of the line, as the app's sale lines hold it.
  double get discountPercent {
    final gross = quantity * unitPrice;
    return gross <= 0 ? 0 : discountAmount / gross * 100;
  }

  /// Price per unit after the discount, for purchase lines (which have no
  /// discount field).
  double get netUnitPrice => quantity <= 0
      ? unitPrice
      : (quantity * unitPrice - discountAmount) / quantity;
}

/// A Vyapar sale, purchase or return, with what was paid at the time.
class VyaparDocument {
  const VyaparDocument({
    required this.kind,
    required this.partyName,
    required this.date,
    required this.number,
    required this.lines,
    required this.total,
    required this.paidAmount,
    required this.paymentMode,
    this.notes = '',
  });

  final VyaparDocumentKind kind;
  final String partyName;
  final DateTime date;

  /// Vyapar's own number, with its prefix (for example `INV-12`). Empty when
  /// Vyapar has none (purchases are numbered by the supplier).
  final String number;
  final List<VyaparDocumentLine> lines;

  /// Bill total in Vyapar.
  final double total;

  /// Paid when the bill was made (cash sale, part payment).
  final double paidAmount;

  /// `cash`, `upi`, `cheque`, `bank_transfer` or `other`.
  final String paymentMode;
  final String notes;

  VyaparDocument withNumber(String number) => VyaparDocument(
    kind: kind,
    partyName: partyName,
    date: date,
    number: number,
    lines: lines,
    total: total,
    paidAmount: paidAmount,
    paymentMode: paymentMode,
    notes: notes,
  );
}

/// Money received from a customer (in) or paid to a supplier (out) after the
/// bill, in Vyapar's Payment-In / Payment-Out.
class VyaparPayment {
  const VyaparPayment({
    required this.isReceived,
    required this.partyName,
    required this.date,
    required this.amount,
    required this.paymentMode,
    this.reference = '',
    this.notes = '',
  });

  final bool isReceived;
  final String partyName;
  final DateTime date;
  final double amount;
  final String paymentMode;
  final String reference;
  final String notes;
}
