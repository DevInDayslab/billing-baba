import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/inventory/models/item_vyapar_settings.dart';
import 'package:flutter/services.dart';

/// Shared rules for typing batch/expiry dates: dd/mm/yyyy by default, or
/// mm/yyyy when the item settings choose the month/year format.
bool expiryFormatIsMonthYear(String? formatId) =>
    ItemFieldCatalog.batchDateFormatIsMonthYear(formatId);

List<int> expiryMaskGroups(String? formatId) =>
    expiryFormatIsMonthYear(formatId) ? const [2, 4] : const [2, 2, 4];

String expiryHint(String? formatId) =>
    expiryFormatIsMonthYear(formatId) ? 'mm/yyyy' : 'dd/mm/yyyy';

/// Length of a fully typed, masked entry (digits plus slashes).
int expiryFullLength(String? formatId) {
  final groups = expiryMaskGroups(formatId);
  return groups.fold<int>(0, (a, b) => a + b) + groups.length - 1;
}

String displayExpiry(DateTime? date, String? formatId) =>
    formatExpiry(date, monthYear: expiryFormatIsMonthYear(formatId));

final _monthYearText = RegExp(r'^\d{1,2}/\d{4}$');

/// Parses a typed entry. A month/year entry is the last day of the month for
/// an expiry and the first day for a manufacture date. Null when invalid.
DateTime? parseTypedExpiry(String text, {required bool isExpiry}) {
  final trimmed = text.trim();
  final parsed = parseExpiry(trimmed);
  if (parsed == null) return null;
  if (!isExpiry && _monthYearText.hasMatch(trimmed)) {
    return DateTime(parsed.year, parsed.month);
  }
  return parsed;
}

/// Keeps digits only and inserts `/` after each group as you type.
class ExpiryDateMaskFormatter extends TextInputFormatter {
  ExpiryDateMaskFormatter(String? formatId)
    : groups = expiryMaskGroups(formatId);

  final List<int> groups;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final max = groups.fold<int>(0, (a, b) => a + b);
    final kept = digits.length > max ? digits.substring(0, max) : digits;
    final out = StringBuffer();
    var index = 0;
    for (var g = 0; g < groups.length && index < kept.length; g++) {
      final end = (index + groups[g]).clamp(0, kept.length);
      if (g > 0) out.write('/');
      out.write(kept.substring(index, end));
      index = end;
    }
    final text = out.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
