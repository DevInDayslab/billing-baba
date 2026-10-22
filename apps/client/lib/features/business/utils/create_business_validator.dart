import 'package:billing_baba/features/business/models/create_business_input.dart';
import 'package:billing_baba/shared/utils/validate_ifsc.dart';
import 'package:billing_baba/shared/utils/validators.dart';

/// Client-side validation for the create-business form.
abstract final class CreateBusinessValidator {
  static Map<String, String> validate(CreateBusinessInput input) {
    final errors = <String, String>{};

    void add(String field, String? message) {
      if (message != null) errors[field] = message;
    }

    add('name', Validators.businessName(input.name));
    add('owner_name', Validators.ownerName(input.ownerName));
    add('phone', Validators.requiredPhone(input.phone));
    add('email', Validators.email(input.email));
    add('gstin', Validators.gstin(input.gstin));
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
