import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';

/// Structured parts recovered from a single-line Indian address.
class ParsedIndianAddress {
  const ParsedIndianAddress({
    required this.addressLine,
    required this.city,
    required this.pincode,
    this.state,
  });

  final String addressLine;
  final String city;
  final String pincode;

  /// Matched entry from the known state list, or `null` when none was found.
  final String? state;
}

/// Best-effort split of a free-form Indian address (e.g. the GST portal
/// address) into address line, city, state and pincode.
///
/// Example: `B-1, Mohan Estate, Badarpur, South Delhi, Delhi — 110044`
/// → line `B-1, Mohan Estate, Badarpur`, city `South Delhi`,
/// state `Delhi`, pincode `110044`.
abstract final class IndianAddressParser {
  static final _pincodePattern = RegExp(r'(?<!\d)(\d{3})\s?(\d{3})(?!\d)');
  static final _separatorPattern = RegExp(r'[,\n]+');
  static final _edgeJunkPattern = RegExp(r'^[\s\-–—,.:]+|[\s\-–—,.:]+$');

  static ParsedIndianAddress parse(
    String raw, {
    Iterable<String> states = SaleDropdownOptions.indianStates,
  }) {
    var text = raw.trim();

    var pincode = '';
    final pinMatches = _pincodePattern.allMatches(text).toList();
    if (pinMatches.isNotEmpty) {
      // The pincode is conventionally the last 6-digit group.
      final match = pinMatches.last;
      pincode = '${match.group(1)}${match.group(2)}';
      text = text.replaceRange(match.start, match.end, ',');
    }

    final parts = text
        .split(_separatorPattern)
        .map((part) => part.replaceAll(_edgeJunkPattern, '').trim())
        .where((part) => part.isNotEmpty)
        .toList();

    if (parts.isNotEmpty && parts.last.toLowerCase() == 'india') {
      parts.removeLast();
    }

    String? state;
    if (parts.isNotEmpty) {
      state = _matchState(parts.last, states);
      if (state != null) parts.removeLast();
    }

    var city = '';
    if (parts.length > 1) {
      city = parts.removeLast();
    }

    return ParsedIndianAddress(
      addressLine: parts.join(', '),
      city: city,
      pincode: pincode,
      state: state,
    );
  }

  static String? _matchState(String token, Iterable<String> states) {
    final lower = token.trim().toLowerCase();
    if (lower.isEmpty) return null;
    for (final state in states) {
      if (state.toLowerCase() == lower) return state;
    }
    return null;
  }
}
