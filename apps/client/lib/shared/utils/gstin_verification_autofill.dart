import 'package:billing_baba/features/parties/models/gstin_verification_response.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';

/// Maps GST verification payloads into create-business / profile form values.
abstract final class GstinVerificationAutofill {
  static const _gstStateCodeToName = <String, String>{
    '01': 'Jammu and Kashmir',
    '02': 'Himachal Pradesh',
    '03': 'Punjab',
    '04': 'Chandigarh',
    '05': 'Uttarakhand',
    '06': 'Haryana',
    '07': 'Delhi',
    '08': 'Rajasthan',
    '09': 'Uttar Pradesh',
    '10': 'Bihar',
    '11': 'Sikkim',
    '12': 'Arunachal Pradesh',
    '13': 'Nagaland',
    '14': 'Manipur',
    '15': 'Mizoram',
    '16': 'Tripura',
    '17': 'Meghalaya',
    '18': 'Assam',
    '19': 'West Bengal',
    '20': 'Jharkhand',
    '21': 'Odisha',
    '22': 'Chhattisgarh',
    '23': 'Madhya Pradesh',
    '24': 'Gujarat',
    '26': 'Dadra and Nagar Haveli and Daman and Diu',
    '27': 'Maharashtra',
    '29': 'Karnataka',
    '30': 'Goa',
    '31': 'Lakshadweep',
    '32': 'Kerala',
    '33': 'Tamil Nadu',
    '34': 'Puducherry',
    '35': 'Andaman and Nicobar Islands',
    '36': 'Telangana',
    '37': 'Andhra Pradesh',
    '38': 'Ladakh',
  };

  static String? resolveIndianStateName({
    required String verificationState,
    required String gstin,
    Iterable<String> states = SaleDropdownOptions.indianStates,
  }) {
    final fromLabel = _matchStateName(verificationState, states);
    if (fromLabel != null) return fromLabel;

    final normalized = gstin.trim().toUpperCase();
    if (normalized.length < 2) return null;
    final code = normalized.substring(0, 2);
    final mapped = _gstStateCodeToName[code];
    if (mapped == null) return null;
    return _matchStateName(mapped, states) ?? mapped;
  }

  /// The state's name in the app's spelling for a 2-digit GST state code
  /// (`27` → Maharashtra), or null if the code is unknown.
  static String? stateNameForCode(String? code) {
    final trimmed = code?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final mapped = _gstStateCodeToName[trimmed.padLeft(2, '0')];
    if (mapped == null) return null;
    return _matchStateName(mapped, SaleDropdownOptions.indianStates) ?? mapped;
  }

  /// The 2-digit GST state code for a state name, or null if the name is
  /// not an Indian state. Parties store the code; the app shows the name.
  static String? stateCodeForName(String? name) {
    final wanted = name?.trim().toLowerCase().replaceAll('&', 'and') ?? '';
    if (wanted.isEmpty) return null;
    for (final entry in _gstStateCodeToName.entries) {
      if (entry.value.toLowerCase() == wanted) return entry.key;
    }
    return null;
  }

  static List<String> mapNatureOfBusinessToTypes(
    List<String> natureLabels,
    List<String> allowedTypes,
  ) {
    if (natureLabels.isEmpty || allowedTypes.isEmpty) return const [];

    final matched = <String>{};
    for (final nature in natureLabels) {
      final lower = nature.trim().toLowerCase();
      if (lower.isEmpty) continue;

      for (final type in allowedTypes) {
        final typeLower = type.toLowerCase();
        if (lower.contains(typeLower) || typeLower.contains(lower)) {
          matched.add(type);
        }
      }

      if (lower.contains('retail')) matched.add('Retail');
      if (lower.contains('wholesale')) matched.add('Wholesale');
      if (lower.contains('manufactur')) matched.add('Manufacturing');
      if (lower.contains('service')) matched.add('Service');
    }

    return allowedTypes.where(matched.contains).toList();
  }

  static String? extractPincode(String address) {
    final match = RegExp(r'\b(\d{6})\b').firstMatch(address);
    return match?.group(1);
  }

  /// Party GST type from verified GSTIN details (Regular, Composition, etc.).
  static String gstTypeForVerifiedDetails(GstinDetails data) {
    final taxpayerType = data.taxpayerType.trim();
    if (taxpayerType.isNotEmpty) {
      return mapTaxpayerTypeToGstType(taxpayerType);
    }
    return 'Registered Business - Regular';
  }

  /// Maps GST portal [taxpayerType] (e.g. Regular, Composition) to party GST type.
  static String mapTaxpayerTypeToGstType(String taxpayerType) {
    final normalized = taxpayerType.trim().toLowerCase();
    if (normalized.contains('composition')) {
      return 'Registered Business - Composition';
    }
    if (normalized.contains('sez')) {
      return 'SEZ';
    }
    if (normalized.contains('overseas')) {
      return 'Overseas';
    }
    return 'Registered Business - Regular';
  }

  static String? _matchStateName(String raw, Iterable<String> states) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    for (final state in states) {
      if (state.toLowerCase() == trimmed.toLowerCase()) return state;
    }

    final lower = trimmed.toLowerCase();
    for (final state in states) {
      final stateLower = state.toLowerCase();
      if (stateLower.contains(lower) || lower.contains(stateLower)) {
        return state;
      }
    }
    return null;
  }
}
