import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// GoRouter redirect helper — blocks mutating / premium routes in preview mode.
abstract final class LicenseRouteGuard {
  static const _allowedExact = <String>{
    AppRoutes.splash,
    AppRoutes.login,
    AppRoutes.verifyOtp,
    AppRoutes.businessList,
    AppRoutes.accessDenied,
    AppRoutes.plansPricing,
    AppRoutes.subscriptionReview,
    AppRoutes.subscriptionPaymentProcessing,
    AppRoutes.subscriptionPaymentSuccess,
    AppRoutes.plansPricingLicenseInfo,
    AppRoutes.home,
    AppRoutes.parties,
    AppRoutes.partyDetails,
    AppRoutes.partyGroups,
    AppRoutes.partyHiddenLedger,
    AppRoutes.crm,
    AppRoutes.crmLeads,
    AppRoutes.crmContacts,
    AppRoutes.crmDeals,
    AppRoutes.items,
    AppRoutes.itemsDetail,
    AppRoutes.itemsCategories,
    AppRoutes.itemsBrands,
    AppRoutes.itemsUnits,
    AppRoutes.itemsGodowns,
    AppRoutes.itemsSettings,
    AppRoutes.sale,
    AppRoutes.saleInvoices,
    AppRoutes.saleEstimateQuotation,
    AppRoutes.saleProformaInvoice,
    AppRoutes.salePaymentIn,
    AppRoutes.saleOrder,
    AppRoutes.saleDeliveryChallan,
    AppRoutes.saleJobWorkOut,
    AppRoutes.saleReturnCreditNote,
    AppRoutes.saleFa,
    AppRoutes.otherIncome,
    AppRoutes.saleCashAndBank,
    AppRoutes.purchase,
    AppRoutes.purchaseBills,
    AppRoutes.purchasePaymentOut,
    AppRoutes.purchaseExpenses,
    AppRoutes.purchaseOrder,
    AppRoutes.purchaseReturnDebitNote,
    AppRoutes.purchaseFa,
    AppRoutes.loanAccounts,
    AppRoutes.loanAccountDetail,
    AppRoutes.reports,
    AppRoutes.reportsDashboard,
    AppRoutes.reportsSales,
    AppRoutes.reportsPurchase,
    AppRoutes.reportsStock,
    AppRoutes.reportsStockSummary,
    AppRoutes.reportsItemDetail,
    AppRoutes.reportsParty,
    AppRoutes.reportsGst,
    AppRoutes.collaboration,
    AppRoutes.collaborationSyncShare,
    AppRoutes.otherProducts,
    AppRoutes.otherProductsAccounts,
    AppRoutes.settings,
    AppRoutes.settingsGeneral,
    AppRoutes.settingsTransaction,
    AppRoutes.settingsTaxes,
    AppRoutes.settingsPreferences,
    AppRoutes.settingsPrint,
    AppRoutes.settingsTransactionMessages,
    AppRoutes.settingsParty,
    AppRoutes.settingsServiceReminders,
    AppRoutes.settingsAccounting,
    AppRoutes.settingsMultiCurrency,
    AppRoutes.settingsBackup,
    AppRoutes.settingsNotifications,
    AppRoutes.settingsReports,
    AppRoutes.editProfile,
    AppRoutes.userProfile,
    AppRoutes.notifications,
    AppRoutes.accountant,
    AppRoutes.journalEntries,
    AppRoutes.viewSale,
  };

  static bool isPreviewExperience(Ref ref) {
    final entitlements = ref.read(accountEntitlementsProvider);
    return entitlements == null || !entitlements.licensed;
  }

  static String? redirect(Ref ref, String location) {
    if (!isPreviewExperience(ref)) return null;

    if (_allowedExact.contains(location)) return null;

    if (location.startsWith('${AppRoutes.plansPricing}/')) return null;
    if (location.startsWith('${AppRoutes.settingsReports}/')) return null;
    if (location.startsWith('${AppRoutes.reports}/')) return null;
    if (location.startsWith('${AppRoutes.developer}/')) return null;

    if (location.startsWith('${AppRoutes.parties}/import-contacts/')) {
      return null;
    }

    if (_requiresLicense(location)) {
      return AppRoutes.plansPricing;
    }

    return null;
  }

  static bool _requiresLicense(String location) {
    if (location == AppRoutes.pos || location == AppRoutes.saleScreen) {
      return true;
    }

    if (location.startsWith(AppRoutes.utilities)) return true;

    const blockedSegments = <String>[
      '/add',
      '/edit',
      '/duplicate',
      'stock-transfer',
    ];
    for (final segment in blockedSegments) {
      if (location.contains(segment)) return true;
    }

    return false;
  }
}
