import 'package:billing_baba/features/auth/models/business_summary.dart';
import 'package:billing_baba/features/business/models/create_business_input.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/licensing/domain/gst_company_limit.dart';
import 'package:billing_baba/shared/utils/validate_ifsc.dart';
import 'package:billing_baba/shared/utils/validators.dart';

/// Client-side validation for the create-business form.
abstract final class CreateBusinessValidator {
  static Map<String, String> validate(
    CreateBusinessInput input, {
    AccountEntitlements? entitlements,
    Iterable<BusinessSummary>? ownedBusinesses,
  }) {
    final errors = <String, String>{};

    void add(String field, String? message) {
      if (message != null) errors[field] = message;
    }

    add('name', Validators.businessName(input.name));
    add('owner_name', Validators.ownerName(input.ownerName));
    add('phone', Validators.requiredPhone(input.phone));
    add('email', Validators.email(input.email));
    add('gstin', Validators.gstin(input.gstin));
    final gstTrimmed = input.gstin?.trim();
    if (entitlements != null &&
        !entitlements.licensed &&
        gstTrimmed != null &&
        gstTrimmed.isNotEmpty) {
      errors['gstin'] =
          'An active subscription is required to register GST on a company.';
    }
    final gstLimitError = GstCompanyLimit.validateGstAttachment(
      entitlements: entitlements,
      ownedBusinesses: ownedBusinesses,
      existingGstin: null,
      newGstin: input.gstin,
    );
    if (gstLimitError != null) {
      errors['gstin'] = gstLimitError;
    }
    add(
      'business_type',
      Validators.requiredSelection(
        input.businessType,
        fieldName: 'Business type',
      ),
    );
    add(
      'state',
      Validators.requiredSelection(input.state, fieldName: 'State'),
    );
    add(
      'currency',
      Validators.requiredSelection(input.currency, fieldName: 'Currency'),
    );
    add('pincode', Validators.pincode(input.pincode));
    add('upi_id', Validators.upiId(input.upiId));

    final bank = input.bankDetails;
    if (bank.ifsc.trim().isNotEmpty && !validateIfsc(bank.ifsc)) {
      errors['bank_ifsc'] = 'Invalid IFSC';
    }

    return errors;
  }
}
