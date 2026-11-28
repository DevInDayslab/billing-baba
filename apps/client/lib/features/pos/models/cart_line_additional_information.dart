/// Bill line notes (IMEI, serial, etc.) — up to three values per cart line.
const cartLineMaxAdditionalInformationFields = 3;

const _fieldSeparator = '\n';

List<String> normalizeCartLineAdditionalFields({
  List<String>? fields,
  String? legacySingleLine,
}) {
  final resolved = <String>[];
  if (fields != null && fields.isNotEmpty) {
    for (final value in fields) {
      if (resolved.length >= cartLineMaxAdditionalInformationFields) break;
      resolved.add(value.trim());
    }
  } else if (legacySingleLine != null && legacySingleLine.trim().isNotEmpty) {
    for (final part in legacySingleLine.split(_fieldSeparator)) {
      if (resolved.length >= cartLineMaxAdditionalInformationFields) break;
      final trimmed = part.trim();
      if (trimmed.isNotEmpty) resolved.add(trimmed);
    }
    if (resolved.isEmpty) {
      resolved.add(legacySingleLine.trim());
    }
  }

  while (resolved.length < cartLineMaxAdditionalInformationFields) {
    resolved.add('');
  }
  return resolved;
}

String cartLineAdditionalInformationForBill(List<String> fields) {
  return fields
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .join(_fieldSeparator);
}

String cartLineAdditionalInformationForSerialNo(List<String> fields) {
  return cartLineAdditionalInformationForBill(fields);
}

List<String> cartLineAdditionalFieldsFromSerialNo(String? serialNo) {
  return normalizeCartLineAdditionalFields(legacySingleLine: serialNo);
}
