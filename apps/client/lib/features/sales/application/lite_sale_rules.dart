import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/shared/utils/validators.dart';

/// What stops a Lite Sale from being saved, or null when it can be.
///
/// The customer name and at least one item are required. The phone is
/// optional, but a number that is typed must be a valid 10 digit one.
String? liteSaleValidationError(AddSaleFormState form) {
  if (form.billingName.trim().isEmpty) return 'Enter the customer name';
  if (!form.hasValidLineItems) return 'Add at least one item';
  final phone = form.phone.trim();
  if (phone.isNotEmpty) return Validators.requiredPhone(phone);
  return null;
}

/// Lite Sale has no separate cash / credit switch: "Fully Received" is a cash
/// sale, anything less is a credit sale with a balance.
bool liteSaleFullyReceived(AddSaleFormState form) =>
    form.saleType == SaleType.cash;
