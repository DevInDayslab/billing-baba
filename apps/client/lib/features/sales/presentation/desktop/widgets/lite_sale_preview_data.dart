import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/invoice_preview_widget.dart';

/// What the Lite Sale live preview draws: the bill as typed so far.
InvoicePreviewData liteSalePreviewData(
  AddSaleFormState form,
  BusinessProfileModel? profile,
) {
  final lines = form.items.where(
    (line) => line.itemName.trim().isNotEmpty && line.qty > 0,
  );
  final number = form.invoiceNumber.trim();
  return InvoicePreviewData(
    businessName: profile?.name ?? 'My Business',
    address: profile?.address,
    phone: profile?.phone,
    gstin: profile?.gstin,
    logoUrl: profile?.logoUrl,
    items: [
      for (final line in lines)
        InvoicePreviewItem(
          name: line.itemName.trim(),
          qty: line.qty,
          rate: line.pricePerUnit,
          amount: line.amount,
        ),
    ],
    subtotal: form.subtotal,
    tax: form.totalTax,
    total: form.invoiceTotal,
    date: form.invoiceDate ?? DateTime.now(),
    invoiceNumber: number.isEmpty || number == 'Auto' ? '-' : number,
    customerName: form.billingName.trim().isEmpty
        ? null
        : form.billingName.trim(),
  );
}
