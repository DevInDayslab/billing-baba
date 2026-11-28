import 'package:billing_baba/features/business/models/create_business_request.dart';
import 'package:billing_baba/shared/utils/validate_ifsc.dart';
import 'package:billing_baba/shared/utils/validators.dart';

class CreateBusinessBankDetails {
  const CreateBusinessBankDetails({
    this.displayName = '',
    this.bankName = '',
    this.accountNumber = '',
    this.ifsc = '',
  });

  final String displayName;
  final String bankName;
  final String accountNumber;
  final String ifsc;

  bool get hasAny =>
      displayName.trim().isNotEmpty ||
      bankName.trim().isNotEmpty ||
      accountNumber.trim().isNotEmpty ||
      ifsc.trim().isNotEmpty;

  Map<String, dynamic>? toCreateBankBody({
    required String fallbackDisplayName,
  }) {
    if (!hasAny) return null;
    final display = displayName.trim().isNotEmpty
        ? displayName.trim()
        : fallbackDisplayName.trim();
    if (display.isEmpty) return null;

    return {
      'display_name': display,
      if (bankName.trim().isNotEmpty) 'bank_name': bankName.trim(),
      if (accountNumber.trim().isNotEmpty)
        'account_number': accountNumber.trim(),
      if (ifsc.trim().isNotEmpty) 'ifsc': normalizeIfsc(ifsc),
      'is_default': true,
    };
  }
}

class CreateBusinessInput {
  const CreateBusinessInput({
    required this.name,
    required this.ownerName,
    required this.phone,
    required this.businessType,
    required this.state,
    required this.currency,
    this.email = '',
    this.gstin = '',
    this.address = '',
    this.businessCategory = '',
    this.pincode = '',
    this.upiId = '',
    this.bankDetails = const CreateBusinessBankDetails(),
  });

  final String name;
  final String ownerName;
  final String phone;
  final String email;
  final String gstin;
  final String businessType;
  final String state;
  final String currency;
  final String address;
  final String businessCategory;
  final String pincode;
  final String upiId;
  final CreateBusinessBankDetails bankDetails;

  CreateBusinessRequest toRequest() {
    final normalizedPincode = Validators.normalizePincode(pincode);
    final trimmedUpi = upiId.trim();

    return CreateBusinessRequest(
      name: name.trim(),
      ownerName: ownerName.trim(),
      phone: phone.trim(),
      email: email.trim(),
      gstin: gstin.trim().toUpperCase(),
      businessType: businessType,
      businessCategory: businessCategory,
      state: state,
      currency: currency,
      address: address.trim(),
      pincode: normalizedPincode,
      upiId: trimmedUpi.isEmpty ? null : trimmedUpi,
    );
  }
}
