import 'package:billing_baba/features/print/models/printable_document.dart';
import 'package:billing_baba/features/print/models/printable_document_kind.dart';
import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';

/// How a document is turned into a PDF.
enum PrintPath {
  /// The app's own layout from Print settings (regular or thermal).
  appLayout,

  /// The GST commercial A4 layout.
  commercial,

  /// The Modern A4 layout with the accent colour.
  modern,

  /// BillingBaba bills: boxed tax invoice with HSN summary.
  classicTax,

  /// BillingBaba bills: quotation with item photos.
  photoQuotation,

  /// BillingBaba bills: retail GST bill with UPI QR.
  retailGst,

  /// The kind's own template (vouchers, challans without prices…).
  registry,
}

abstract final class PrintTemplateSelector {
  static PrintPath select(
    PrintableDocument document,
    PrintSettings settings,
    InvoiceTemplateChoice choice,
  ) {
    if (document.kind == PrintableDocumentKind.deliveryChallan &&
        !document.deliveryChallanShowPricing) {
      // Only the commercial template can hide rates, tax and amounts.
      return PrintPath.registry;
    }
    if (!document.kind.isCommercial || !document.hasLineItems) {
      return PrintPath.registry;
    }
    if (settings.printerType == PrinterType.thermal) return PrintPath.appLayout;
    return switch (choice.id) {
      InvoiceTemplateId.standard => PrintPath.appLayout,
      InvoiceTemplateId.commercial => PrintPath.commercial,
      InvoiceTemplateId.modern => PrintPath.modern,
      InvoiceTemplateId.classicTax => PrintPath.classicTax,
      InvoiceTemplateId.photoQuotation => PrintPath.photoQuotation,
      InvoiceTemplateId.retailGst => PrintPath.retailGst,
    };
  }
}
