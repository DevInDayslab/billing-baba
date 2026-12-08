import 'package:billing_baba/core/constants/storage_keys.dart';

/// Keys inside the `client_preferences` JSON on `business_settings`.
abstract final class BusinessClientPreferenceKeys {
  static const general = StorageKeys.generalSettings;
  static const party = StorageKeys.partySettings;
  static const accounting = StorageKeys.accountingSettings;
  static const gstTax = StorageKeys.gstTaxSettings;
  static const item = StorageKeys.itemSettings;
  static const expiryTracking = StorageKeys.expiryTrackingSettings;
  static const saleInvoice = StorageKeys.saleInvoiceSettings;
  static const print = StorageKeys.printSettings;
  static const transactionMessages = StorageKeys.transactionMessageSettings;
  static const reminders = StorageKeys.reminderSettings;

  /// `{id: standard|commercial|modern, accent?: #rrggbb}`; also set from WhatsApp.
  static const invoiceTemplate = 'invoice_template';

  static const all = <String>[
    general,
    party,
    accounting,
    gstTax,
    item,
    expiryTracking,
    saleInvoice,
    print,
    transactionMessages,
    reminders,
    invoiceTemplate,
  ];

  static String storageKeyFor(String preferenceKey, String businessId) {
    if (preferenceKey == saleInvoice) {
      return '${StorageKeys.saleInvoiceSettings}_$businessId.json';
    }
    if (preferenceKey == transactionMessages) {
      return '${StorageKeys.transactionMessageSettings}_$businessId.json';
    }
    return '${preferenceKey}_$businessId';
  }
}
