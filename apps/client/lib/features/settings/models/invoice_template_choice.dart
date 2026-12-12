import 'package:flutter/foundation.dart';

/// Which layout A4 documents use (`client_preferences.invoice_template`).
///
/// The same value drives the app's own prints, the PDFs the server makes
/// for sharing, and the choice the owner makes on WhatsApp.
enum InvoiceTemplateId {
  standard,
  commercial,
  modern,

  // "BillingBaba bills".
  classicTax,
  photoQuotation,
  retailGst;

  bool get isBillingBabaBill =>
      this == classicTax || this == photoQuotation || this == retailGst;
}

/// Accent colours offered for the Modern template. Same values as the
/// WhatsApp assistant's colour names (api `template-tools.ts`).
const kTemplateAccents = <String, String>{
  'Blue': '#1d4ed8',
  'Sky': '#0284c7',
  'Navy': '#1e3a8a',
  'Teal': '#0f766e',
  'Green': '#15803d',
  'Red': '#b91c1c',
  'Maroon': '#7f1d1d',
  'Orange': '#c2410c',
  'Gold': '#a16207',
  'Purple': '#7e22ce',
  'Pink': '#be185d',
  'Black': '#111827',
  'Grey': '#475569',
};

final _hex = RegExp(r'^#[0-9a-fA-F]{6}$');

@immutable
class InvoiceTemplateChoice {
  const InvoiceTemplateChoice({
    this.id = InvoiceTemplateId.standard,
    this.accentHex,
  });

  factory InvoiceTemplateChoice.fromJson(Map<String, dynamic>? json) {
    final rawId = json?['id'];
    final id = InvoiceTemplateId.values.firstWhere(
      (v) => v.name == rawId,
      orElse: () => InvoiceTemplateId.standard,
    );
    final accent = json?['accent'];
    return InvoiceTemplateChoice(
      id: id,
      accentHex: accent is String && _hex.hasMatch(accent)
          ? accent.toLowerCase()
          : null,
    );
  }

  final InvoiceTemplateId id;

  /// `#rrggbb`, used by the Modern template; null means its default (slate).
  final String? accentHex;

  Map<String, dynamic> toJson() => {
    'id': id.name,
    if (accentHex != null) 'accent': accentHex,
  };

  InvoiceTemplateChoice copyWith({
    InvoiceTemplateId? id,
    String? accentHex,
    bool clearAccent = false,
  }) => InvoiceTemplateChoice(
    id: id ?? this.id,
    accentHex: clearAccent ? null : (accentHex ?? this.accentHex),
  );

  @override
  bool operator ==(Object other) =>
      other is InvoiceTemplateChoice &&
      other.id == id &&
      other.accentHex == accentHex;

  @override
  int get hashCode => Object.hash(id, accentHex);
}
