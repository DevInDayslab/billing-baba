/// Normalized contact row for party import (Google or device staging).
class ContactImportRow {
  const ContactImportRow({
    required this.displayName,
    required this.primaryPhone,
    required this.phones,
    this.email,
    this.address,
  });

  final String displayName;
  final String primaryPhone;
  final List<String> phones;
  final String? email;
  final String? address;
}
