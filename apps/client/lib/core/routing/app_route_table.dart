import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/providers/cold_start_warm_provider.dart';
import 'package:billing_baba/core/routing/app_navigator_key.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/sync/application/sync_engine_lifecycle_provider.dart';
import 'package:billing_baba/features/accounting/application/accounting_route_guard.dart';
import 'package:billing_baba/features/accounting/presentation/accountant_hub_page.dart';
import 'package:billing_baba/features/accounting/presentation/journal_entries_page.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/presentation/login_page.dart';
import 'package:billing_baba/features/auth/presentation/splash_page.dart';
import 'package:billing_baba/features/auth/presentation/user_profile_page.dart';
import 'package:billing_baba/features/auth/presentation/verify_otp_page.dart';
import 'package:billing_baba/features/business/presentation/business_list_page.dart';
import 'package:billing_baba/features/business/presentation/edit_profile_page.dart';
import 'package:billing_baba/features/business/utils/switch_company_debug_log.dart';
import 'package:billing_baba/features/collaboration/application/account_company_access_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_bootstrap_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_provider.dart';
import 'package:billing_baba/features/collaboration/application/permission_service_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_session.dart';
import 'package:billing_baba/features/collaboration/guards/access_denied_page.dart';
import 'package:billing_baba/features/collaboration/guards/permission_guard.dart';
import 'package:billing_baba/features/collaboration/presentation/sync_share_page.dart';
import 'package:billing_baba/features/crm/presentation/crm_page.dart';
import 'package:billing_baba/features/dashboard/presentation/coming_soon_page.dart';
import 'package:billing_baba/features/dashboard/presentation/home_page.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/dashboard_page.dart';
import 'package:billing_baba/features/developer/models/developer_sub_route.dart';
import 'package:billing_baba/features/developer/presentation/developer_components_page.dart';
import 'package:billing_baba/features/developer/presentation/diagnostics_page.dart';
import 'package:billing_baba/features/developer/presentation/table_filters_playground_page.dart';
import 'package:billing_baba/features/drive/presentation/drive_page.dart';
import 'package:billing_baba/features/inventory/presentation/add_items_barcode_screen.dart';
import 'package:billing_baba/features/inventory/presentation/brands_screen.dart';
import 'package:billing_baba/features/inventory/presentation/categories_screen.dart';
import 'package:billing_baba/features/inventory/presentation/godowns_screen.dart';
import 'package:billing_baba/features/inventory/presentation/item_details_screen.dart';
import 'package:billing_baba/features/inventory/presentation/items_page.dart';
import 'package:billing_baba/features/inventory/presentation/units_screen.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/guards/license_route_guard.dart';
import 'package:billing_baba/features/loans/presentation/add_loan_account_page.dart';
import 'package:billing_baba/features/loans/presentation/add_loan_transaction_page.dart';
import 'package:billing_baba/features/loans/presentation/loan_account_detail_page.dart';
import 'package:billing_baba/features/notifications/presentation/mobile/notification_settings_screen.dart';
import 'package:billing_baba/features/notifications/presentation/notifications_page.dart';
import 'package:billing_baba/features/other_income/presentation/add_other_income_page.dart';
import 'package:billing_baba/features/other_products/presentation/other_products_accounts_page.dart';
import 'package:billing_baba/features/other_products/presentation/other_products_page.dart';
import 'package:billing_baba/features/parties/presentation/parties_page.dart';
import 'package:billing_baba/features/referral/presentation/refer_and_earn_page.dart';
import 'package:billing_baba/features/plans_pricing/presentation/plans_pricing_page.dart';
import 'package:billing_baba/features/plans_pricing/presentation/standalone_plans_frame.dart';
import 'package:billing_baba/features/purchases/presentation/add_debit_note_page.dart';
import 'package:billing_baba/features/purchases/presentation/add_expense_page.dart';
import 'package:billing_baba/features/purchases/presentation/add_payment_out_page.dart';
import 'package:billing_baba/features/purchases/presentation/add_purchase_fa_page.dart';
import 'package:billing_baba/features/purchases/presentation/add_purchase_order_page.dart';
import 'package:billing_baba/features/purchases/presentation/add_purchase_page.dart';
import 'package:billing_baba/features/purchases/presentation/expenses_page.dart';
import 'package:billing_baba/features/purchases/presentation/payment_out_page.dart';
import 'package:billing_baba/features/purchases/presentation/purchase_bills_page.dart';
import 'package:billing_baba/features/purchases/presentation/purchase_fa_page.dart';
import 'package:billing_baba/features/purchases/presentation/purchase_order_page.dart';
import 'package:billing_baba/features/purchases/presentation/purchase_return_page.dart';
import 'package:billing_baba/features/recycle_bin/presentation/recycle_bin_page.dart';
import 'package:billing_baba/features/reports/presentation/mobile/models/stock_summary_mobile_filters.dart';
import 'package:billing_baba/features/reports/presentation/mobile/screens/mobile_item_detail_report_screen.dart';
import 'package:billing_baba/features/reports/presentation/mobile/screens/mobile_report_group_screen.dart';
import 'package:billing_baba/features/reports/presentation/mobile/screens/mobile_report_subsection_screen.dart';
import 'package:billing_baba/features/reports/presentation/mobile/screens/mobile_reports_hub_screen.dart';
import 'package:billing_baba/features/reports/presentation/mobile/screens/mobile_stock_summary_screen.dart';
import 'package:billing_baba/features/reports/presentation/reports_page.dart';
import 'package:billing_baba/features/sale_screen/application/sale_create_route_redirect.dart';
import 'package:billing_baba/features/sale_screen/application/sale_edit_route_redirect.dart';
import 'package:billing_baba/features/sale_screen/presentation/sale_screen_entry_page.dart';
import 'package:billing_baba/features/sales/presentation/add_credit_note_page.dart';
import 'package:billing_baba/features/sales/presentation/add_delivery_challan_page.dart';
import 'package:billing_baba/features/sales/presentation/add_estimate_page.dart';
import 'package:billing_baba/features/sales/presentation/add_job_work_page.dart';
import 'package:billing_baba/features/sales/presentation/add_payment_in_page.dart';
import 'package:billing_baba/features/sales/presentation/add_proforma_page.dart';
import 'package:billing_baba/features/sales/presentation/add_sale_fa_page.dart';
import 'package:billing_baba/features/sales/presentation/add_sale_order_page.dart';
import 'package:billing_baba/features/sales/presentation/add_sale_page.dart';
import 'package:billing_baba/features/sales/presentation/delivery_challan_page.dart';
import 'package:billing_baba/features/sales/presentation/estimate_quotation_page.dart';
import 'package:billing_baba/features/sales/presentation/job_work_out_page.dart';
import 'package:billing_baba/features/sales/presentation/mobile/sale_invoice_more_settings_page.dart';
import 'package:billing_baba/features/sales/presentation/payment_in_page.dart';
import 'package:billing_baba/features/sales/presentation/proforma_invoice_page.dart';
import 'package:billing_baba/features/sales/presentation/sale_fa_page.dart';
import 'package:billing_baba/features/sales/presentation/sale_invoices_page.dart';
import 'package:billing_baba/features/sales/presentation/sale_order_page.dart';
import 'package:billing_baba/features/sales/presentation/sale_return_page.dart';
import 'package:billing_baba/features/settings/application/accounting_settings_provider.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:billing_baba/features/settings/application/general_settings_route_guard.dart';
import 'package:billing_baba/features/settings/application/party_settings_provider.dart';
import 'package:billing_baba/features/settings/application/party_settings_route_guard.dart';
import 'package:billing_baba/features/settings/application/print_settings_leave_guard.dart';
import 'package:billing_baba/features/settings/models/accounting_settings.dart';
import 'package:billing_baba/features/settings/models/general_settings.dart';
import 'package:billing_baba/features/settings/models/party_settings.dart';
import 'package:billing_baba/features/settings/models/settings_tab.dart';
import 'package:billing_baba/features/settings/presentation/public_about_page.dart';
import 'package:billing_baba/features/settings/presentation/settings_desktop_route.dart';
import 'package:billing_baba/features/subscription/presentation/mobile/payment_processing_page.dart';
import 'package:billing_baba/features/subscription/presentation/mobile/payment_success_page.dart';
import 'package:billing_baba/features/subscription/presentation/mobile/review_order_summary_page.dart';
import 'package:billing_baba/features/utilities/presentation/barcode_generator_page.dart';
import 'package:billing_baba/features/utilities/presentation/bulk_update_items_page.dart';
import 'package:billing_baba/features/utilities/presentation/export_items_page.dart';
import 'package:billing_baba/features/utilities/presentation/import_items_page.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_catalog_excel_content.dart' show ImportCatalogKind;
import 'package:billing_baba/features/utilities/presentation/import_data_page.dart';
import 'package:billing_baba/features/utilities/presentation/import_parties_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

typedef AppShellBuilder =
    Widget Function(
      BuildContext context,
      GoRouterState state,
      Widget child,
    );

/// Matched only for URL/deep links; content is rendered in [settingsShell].
Page<void> _settingsSectionPage(BuildContext context, GoRouterState state) {
  return const NoTransitionPage<void>(child: SizedBox.shrink());
}

/// Shared GoRouter configuration used by desktop and mobile routers.
GoRouter createAppRouter({
  required Ref ref,
  required AppShellBuilder shellBuilder,
  String initialLocation = AppRoutes.splash,
  bool showSplash = true,
}) {
  ref.watch(companySessionBootstrapProvider);
  ref.watch(coldStartWarmProvider);
  ref.watch(syncEngineLifecycleProvider);
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    refreshListenable: RouterRefreshListenable(ref),
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final location = state.matchedLocation;

      final onSplash = location == AppRoutes.splash;
      final onLogin = location == AppRoutes.login;
      final onOtp = location == AppRoutes.verifyOtp;
      final onBusinessList = location == AppRoutes.businessList;

      if (auth.status == AuthStatus.initializing) {
        if (!showSplash) {
          // Mobile: no splash — stay on / go to login while auth boots.
          return onLogin ? null : AppRoutes.login;
        }
        return onSplash ? null : AppRoutes.splash;
      }

      // Public: users must be able to update without signing in.
      if (location == AppRoutes.about) return null;

      if (onSplash) {
        // Mobile never keeps the splash route.
        if (!showSplash) {
          return switch (auth.status) {
            AuthStatus.authenticated => AppRoutes.home,
            AuthStatus.needsBusinessSelection ||
            AuthStatus.needsBusinessCreation => AppRoutes.businessList,
            AuthStatus.otpSent => AppRoutes.verifyOtp,
            AuthStatus.unauthenticated ||
            AuthStatus.initializing => AppRoutes.login,
          };
        }
        return switch (auth.status) {
          AuthStatus.authenticated => AppRoutes.home,
          AuthStatus.needsBusinessSelection => AppRoutes.businessList,
          AuthStatus.needsBusinessCreation => AppRoutes.businessList,
          AuthStatus.otpSent => AppRoutes.verifyOtp,
          AuthStatus.unauthenticated ||
          AuthStatus.initializing => AppRoutes.login,
        };
      }

      switch (auth.status) {
        case AuthStatus.unauthenticated:
          if (!onLogin) return AppRoutes.login;
        case AuthStatus.otpSent:
          if (!onOtp) return AppRoutes.verifyOtp;
        case AuthStatus.needsBusinessCreation:
        case AuthStatus.needsBusinessSelection:
          // Always leave auth screens once login succeeded.
          if (onLogin || onOtp) {
            SwitchCompanyDebugLog.nav(
              'GoRouter redirect $location → ${AppRoutes.businessList} '
              '(${auth.status.name}, from auth screen)',
            );
            return AppRoutes.businessList;
          }
          // Plans belong to the account, and an account without a plan cannot
          // create a company, so buying one must not require a company.
          if (AppRoutes.isPlansPricingRoute(location)) return null;
          if (!onBusinessList) {
            SwitchCompanyDebugLog.nav(
              'GoRouter redirect $location → ${AppRoutes.businessList} '
              '(${auth.status.name})',
            );
            return AppRoutes.businessList;
          }
        case AuthStatus.authenticated:
          if (onLogin || onOtp) return AppRoutes.home;
          final access = ref.read(accountCompanyAccessProvider);
          if (onBusinessList &&
              access.shouldBlockBusinessListWhenAuthenticated) {
            return AppRoutes.home;
          }
          final licenseRedirect = LicenseRouteGuard.redirect(ref, location);
          if (licenseRedirect != null) return licenseRedirect;
          final permission = ref.read(permissionServiceProvider);
          final permissionRedirect = PermissionGuard.redirect(
            location,
            permission,
          );
          if (permissionRedirect != null) return permissionRedirect;
          final accounting =
              ref.read(accountingSettingsProvider).value ??
              AccountingSettings.defaults();
          final accountingRedirect = AccountingRouteGuard.redirect(
            location,
            accounting,
          );
          if (accountingRedirect != null) return accountingRedirect;
          final general =
              ref.read(generalSettingsProvider).value ??
              GeneralSettings.defaults();
          final generalRedirect = GeneralSettingsRouteGuard.redirect(
            location,
            general,
          );
          if (generalRedirect != null) return generalRedirect;
          final partySettings =
              ref.read(partySettingsProvider).value ?? PartySettings.defaults();
          return PartySettingsRouteGuard.redirect(location, partySettings);
        case AuthStatus.initializing:
          return showSplash ? AppRoutes.splash : AppRoutes.login;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashPage(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: AppRoutes.verifyOtp,
        builder: (context, state) => const VerifyOtpPage(),
      ),
      GoRoute(
        path: AppRoutes.about,
        builder: (context, state) => const PublicAboutPage(),
      ),
      GoRoute(
        path: AppRoutes.businessList,
        pageBuilder: (context, state) {
          const child = BusinessListPage();
          if (AppPlatform.current.isMobile) {
            // Cupertino transitions ignore pointers until the animation
            // finishes. This page's first load was long enough that taps
            // landed in that window and felt frozen.
            return const NoTransitionPage<void>(child: child);
          }
          return MaterialPage<void>(
            key: state.pageKey,
            child: child,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.accessDenied,
        builder: (context, state) => AccessDeniedPage(
          fromRoute: state.uri.queryParameters['from'],
        ),
      ),
      ShellRoute(
        builder: (context, state, child) {
          final status = ref.read(authProvider).status;
          final withoutCompany =
              status == AuthStatus.needsBusinessSelection ||
              status == AuthStatus.needsBusinessCreation;
          if (withoutCompany && AppRoutes.isPlansPricingRoute(state.uri.path)) {
            return StandalonePlansFrame(child: child);
          }
          return shellBuilder(context, state, child);
        },
        routes: [
          GoRoute(
            path: AppRoutes.home,
            builder: (context, state) => const HomePage(),
          ),
          GoRoute(
            path: AppRoutes.accountant,
            builder: (context, state) => const AccountantHubPage(),
            routes: [
              GoRoute(
                path: 'journal-entries',
                builder: (context, state) => const JournalEntriesPage(),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.notifications,
            builder: (context, state) => const NotificationsPage(),
          ),
          GoRoute(
            path: AppRoutes.parties,
            redirect: (_, _) => AppRoutes.partyDetails,
          ),
          GoRoute(
            path: AppRoutes.partyDetails,
            builder: (context, state) => const PartiesPage(),
          ),
          GoRoute(
            path: AppRoutes.partyGroups,
            builder: (context, state) => const PartiesPage(),
          ),
          GoRoute(
            path: AppRoutes.partyHiddenLedger,
            builder: (context, state) => const PartiesPage(),
          ),
          GoRoute(
            path: AppRoutes.crm,
            redirect: (_, _) => AppRoutes.crmLeads,
          ),
          GoRoute(
            path: AppRoutes.crmLeads,
            builder: (context, state) =>
                const CrmPage(key: ValueKey('crm_shell')),
          ),
          GoRoute(
            path: AppRoutes.crmContacts,
            builder: (context, state) =>
                const CrmPage(key: ValueKey('crm_shell')),
          ),
          GoRoute(
            path: AppRoutes.crmDeals,
            builder: (context, state) =>
                const CrmPage(key: ValueKey('crm_shell')),
          ),
          GoRoute(
            path: AppRoutes.items,
            builder: (context, state) => const ItemsPage(),
          ),
          GoRoute(
            path: '${AppRoutes.itemsDetail}/:itemId',
            name: 'itemDetails',
            builder: (context, state) => ItemDetailsScreen(
              itemId: state.pathParameters['itemId']!,
              fallbackItem: state.extra,
            ),
          ),
          GoRoute(
            path: AppRoutes.itemsCategories,
            builder: (context, state) => const CategoriesScreen(),
          ),
          GoRoute(
            path: AppRoutes.itemsBrands,
            builder: (context, state) => const BrandsScreen(),
          ),
          GoRoute(
            path: AppRoutes.itemsUnits,
            builder: (context, state) => const UnitsScreen(),
          ),
          GoRoute(
            path: AppRoutes.itemsGodowns,
            builder: (context, state) => const GodownsScreen(),
          ),
          GoRoute(
            path: AppRoutes.itemsStockTransfer,
            // Not implemented: mobile has no stock-transfer screen.
            redirect: (_, _) =>
                AppPlatform.current.isMobile ? AppRoutes.items : null,
            builder: (context, state) =>
                const ComingSoonPage(title: 'Stock Transfer'),
          ),
          GoRoute(
            path: AppRoutes.sale,
            redirect: (context, state) => AppRoutes.saleInvoices,
          ),
          GoRoute(
            path: AppRoutes.pos,
            redirect: (_, _) => AppRoutes.saleScreen,
          ),
          GoRoute(
            path: AppRoutes.saleInvoices,
            builder: (context, state) => const SaleInvoicesPage(),
          ),
          GoRoute(
            path: AppRoutes.addSale,
            name: 'addSale',
            redirect: (context, state) =>
                redirectCreatePathToSaleScreen(ref, state),
            builder: (context, state) => AddSalePage(
              attachOrderIds: state.extra is List<String>
                  ? state.extra! as List<String>
                  : null,
              initialPartyId: state.uri.queryParameters['partyId'],
              initialPartyName: state.uri.queryParameters['partyName'],
            ),
          ),
          GoRoute(
            path: AppRoutes.saleInvoiceMoreSettings,
            builder: (context, state) =>
                const MobileSaleInvoiceMoreSettingsPage(),
          ),
          GoRoute(
            path: '${AppRoutes.editSale}/:invoiceId',
            name: 'editSale',
            redirect: (context, state) =>
                redirectEditPathToSaleScreen(ref, state),
            builder: (context, state) => AddSalePage(
              invoiceId: state.pathParameters['invoiceId'],
            ),
          ),
          GoRoute(
            path: '${AppRoutes.viewSale}/:invoiceId',
            name: 'viewSale',
            builder: (context, state) => AddSalePage(
              invoiceId: state.pathParameters['invoiceId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.saleEstimateQuotation,
            builder: (context, state) => const EstimateQuotationPage(),
          ),
          GoRoute(
            path: AppRoutes.addEstimate,
            name: 'addEstimate',
            redirect: (context, state) =>
                redirectCreatePathToSaleScreen(ref, state),
            builder: (context, state) => const AddEstimatePage(),
          ),
          GoRoute(
            path: '${AppRoutes.duplicateEstimate}/:sourceId',
            name: 'duplicateEstimate',
            builder: (context, state) => AddEstimatePage(
              duplicateFromId: state.pathParameters['sourceId'],
            ),
          ),
          GoRoute(
            path: '${AppRoutes.editEstimate}/:estimateId',
            name: 'editEstimate',
            redirect: (context, state) =>
                redirectEditPathToSaleScreen(ref, state),
            builder: (context, state) => AddEstimatePage(
              estimateId: state.pathParameters['estimateId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.saleProformaInvoice,
            builder: (context, state) => const ProformaInvoicePage(),
          ),
          GoRoute(
            path: AppRoutes.addProforma,
            name: 'addProforma',
            redirect: (context, state) =>
                redirectCreatePathToSaleScreen(ref, state),
            builder: (context, state) => const AddProformaPage(),
          ),
          GoRoute(
            path: '${AppRoutes.editProforma}/:proformaId',
            name: 'editProforma',
            redirect: (context, state) =>
                redirectEditPathToSaleScreen(ref, state),
            builder: (context, state) => AddProformaPage(
              proformaId: state.pathParameters['proformaId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.salePaymentIn,
            builder: (context, state) => const PaymentInPage(),
          ),
          GoRoute(
            path: AppRoutes.otherProductsAccounts,
            redirect: (_, _) {
              final general =
                  ref.read(generalSettingsProvider).value ??
                  GeneralSettings.defaults();
              return general.enableOtherIncome
                  ? AppRoutes.otherIncome
                  : AppRoutes.saleCashAndBank;
            },
          ),
          GoRoute(
            path: AppRoutes.otherIncome,
            builder: (context, state) => const OtherProductsAccountsPage(
              key: ValueKey('other_products_accounts_shell'),
            ),
          ),
          GoRoute(
            path: AppRoutes.saleCashAndBank,
            builder: (context, state) => const OtherProductsAccountsPage(
              key: ValueKey('other_products_accounts_shell'),
            ),
          ),
          GoRoute(
            path: AppRoutes.addOtherIncome,
            name: 'addOtherIncome',
            builder: (context, state) => const AddOtherIncomePage(),
          ),
          GoRoute(
            path: '${AppRoutes.editOtherIncome}/:incomeId',
            name: 'editOtherIncome',
            builder: (context, state) => AddOtherIncomePage(
              incomeId: state.pathParameters['incomeId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.legacyOtherIncome,
            redirect: (_, _) {
              final general =
                  ref.read(generalSettingsProvider).value ??
                  GeneralSettings.defaults();
              return general.enableOtherIncome
                  ? AppRoutes.otherIncome
                  : AppRoutes.saleCashAndBank;
            },
          ),
          GoRoute(
            path: AppRoutes.legacySaleCashAndBank,
            redirect: (_, _) => AppRoutes.saleCashAndBank,
          ),
          GoRoute(
            path: AppRoutes.legacyAddOtherIncome,
            redirect: (_, _) => AppRoutes.addOtherIncome,
          ),
          GoRoute(
            path: '${AppRoutes.legacyEditOtherIncome}/:incomeId',
            redirect: (context, state) =>
                '${AppRoutes.editOtherIncome}/${state.pathParameters['incomeId']}',
          ),
          GoRoute(
            path: AppRoutes.addPaymentIn,
            name: 'addPaymentIn',
            builder: (context, state) => AddPaymentInPage(
              paymentId: state.uri.queryParameters['paymentId'],
              initialPartyId: state.uri.queryParameters['partyId'],
              initialPartyName: state.uri.queryParameters['partyName'],
            ),
          ),
          GoRoute(
            path: AppRoutes.saleOrder,
            builder: (context, state) => const SaleOrderPage(),
          ),
          GoRoute(
            path: AppRoutes.addSaleOrder,
            name: 'addSaleOrder',
            redirect: (context, state) =>
                redirectCreatePathToSaleScreen(ref, state),
            builder: (context, state) => const AddSaleOrderPage(),
          ),
          GoRoute(
            path: '${AppRoutes.editSaleOrder}/:orderId',
            name: 'editSaleOrder',
            redirect: (context, state) =>
                redirectEditPathToSaleScreen(ref, state),
            builder: (context, state) => AddSaleOrderPage(
              orderId: state.pathParameters['orderId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.saleDeliveryChallan,
            builder: (context, state) => const DeliveryChallanPage(),
          ),
          GoRoute(
            path: AppRoutes.addDeliveryChallan,
            name: 'addDeliveryChallan',
            redirect: (context, state) =>
                redirectCreatePathToSaleScreen(ref, state),
            builder: (context, state) => const AddDeliveryChallanPage(),
          ),
          GoRoute(
            path: '${AppRoutes.editDeliveryChallan}/:challanId',
            name: 'editDeliveryChallan',
            redirect: (context, state) =>
                redirectEditPathToSaleScreen(ref, state),
            builder: (context, state) => AddDeliveryChallanPage(
              challanId: state.pathParameters['challanId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.saleJobWorkOut,
            builder: (context, state) => const JobWorkOutPage(),
          ),
          GoRoute(
            path: AppRoutes.addJobWork,
            name: 'addJobWork',
            builder: (context, state) => const AddJobWorkPage(),
          ),
          GoRoute(
            path: '${AppRoutes.editJobWork}/:orderId',
            name: 'editJobWork',
            builder: (context, state) => AddJobWorkPage(
              orderId: state.pathParameters['orderId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.saleReturnCreditNote,
            builder: (context, state) => const SaleReturnPage(),
          ),
          GoRoute(
            path: AppRoutes.saleFa,
            builder: (context, state) => const SaleFaPage(),
          ),
          GoRoute(
            path: AppRoutes.addSaleFa,
            name: 'addSaleFa',
            builder: (context, state) => const AddSaleFaPage(),
          ),
          GoRoute(
            path: '${AppRoutes.editSaleFa}/:batchId',
            name: 'editSaleFa',
            builder: (context, state) => AddSaleFaPage(
              batchId: state.pathParameters['batchId'],
            ),
          ),
          GoRoute(
            path: '${AppRoutes.duplicateSale}/:sourceId',
            name: 'duplicateSale',
            builder: (context, state) => AddSalePage(
              duplicateFromId: state.pathParameters['sourceId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.addCreditNote,
            name: 'addCreditNote',
            redirect: (context, state) =>
                redirectCreatePathToSaleScreen(ref, state),
            builder: (context, state) => AddCreditNotePage(
              fromInvoiceId: state.uri.queryParameters['fromInvoice'],
            ),
          ),
          GoRoute(
            path: '${AppRoutes.editCreditNote}/:creditNoteId',
            name: 'editCreditNote',
            redirect: (context, state) =>
                redirectEditPathToSaleScreen(ref, state),
            builder: (context, state) => AddCreditNotePage(
              creditNoteId: state.pathParameters['creditNoteId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.purchase,
            redirect: (context, state) => AppRoutes.purchaseBills,
          ),
          GoRoute(
            path: AppRoutes.purchaseBills,
            builder: (context, state) => const PurchaseBillsPage(),
          ),
          GoRoute(
            path: AppRoutes.purchasePaymentOut,
            builder: (context, state) => const PaymentOutPage(),
          ),
          GoRoute(
            path: AppRoutes.addPaymentOut,
            name: 'addPaymentOut',
            builder: (context, state) => AddPaymentOutPage(
              paymentId: state.uri.queryParameters['paymentId'],
              initialPartyId: state.uri.queryParameters['partyId'],
              initialPartyName: state.uri.queryParameters['partyName'],
            ),
          ),
          GoRoute(
            path: AppRoutes.purchaseExpenses,
            builder: (context, state) => const ExpensesPage(),
          ),
          GoRoute(
            path: AppRoutes.loanAccounts,
            builder: (context, state) => const OtherProductsAccountsPage(
              key: ValueKey('other_products_accounts_shell'),
            ),
          ),
          GoRoute(
            path: AppRoutes.legacyLoanAccounts,
            redirect: (_, _) => AppRoutes.loanAccounts,
          ),
          GoRoute(
            path: AppRoutes.legacyAddLoanAccount,
            redirect: (_, _) => AppRoutes.addLoanAccount,
          ),
          GoRoute(
            path: '${AppRoutes.legacyEditLoanAccount}/:loanAccountId',
            redirect: (context, state) =>
                '${AppRoutes.editLoanAccount}/${state.pathParameters['loanAccountId']}',
          ),
          GoRoute(
            path: AppRoutes.legacyAddLoanTransaction,
            redirect: (context, state) {
              final loanAccountId = state.uri.queryParameters['loanAccountId'];
              final type = state.uri.queryParameters['type'];
              final query = {
                'loanAccountId': ?loanAccountId,
                'type': ?type,
              };
              return Uri(
                path: AppRoutes.addLoanTransaction,
                queryParameters: query.isEmpty ? null : query,
              ).toString();
            },
          ),
          GoRoute(
            path: '${AppRoutes.legacyLoanAccountDetail}/:loanAccountId',
            redirect: (context, state) =>
                '${AppRoutes.loanAccountDetail}/${state.pathParameters['loanAccountId']}',
          ),
          GoRoute(
            path: '${AppRoutes.loanAccountDetail}/:loanAccountId',
            name: 'loanAccountDetail',
            builder: (context, state) => LoanAccountDetailPage(
              loanAccountId: state.pathParameters['loanAccountId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.addLoanAccount,
            name: 'addLoanAccount',
            builder: (context, state) => const AddLoanAccountPage(),
          ),
          GoRoute(
            path: '${AppRoutes.editLoanAccount}/:loanAccountId',
            name: 'editLoanAccount',
            builder: (context, state) => AddLoanAccountPage(
              loanAccountId: state.pathParameters['loanAccountId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.addLoanTransaction,
            name: 'addLoanTransaction',
            builder: (context, state) => AddLoanTransactionPage(
              loanAccountId: state.uri.queryParameters['loanAccountId'],
              transactionType: state.uri.queryParameters['type'],
            ),
          ),
          GoRoute(
            path: AppRoutes.purchaseOrder,
            builder: (context, state) => const PurchaseOrderPage(),
          ),
          GoRoute(
            path: AppRoutes.purchaseReturnDebitNote,
            builder: (context, state) => const PurchaseReturnPage(),
          ),
          GoRoute(
            path: AppRoutes.addDebitNote,
            name: 'addDebitNote',
            builder: (context, state) => const AddDebitNotePage(),
          ),
          GoRoute(
            path: '${AppRoutes.editDebitNote}/:debitNoteId',
            name: 'editDebitNote',
            builder: (context, state) => AddDebitNotePage(
              debitNoteId: state.pathParameters['debitNoteId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.purchaseFa,
            builder: (context, state) => const PurchaseFaPage(),
          ),
          GoRoute(
            path: AppRoutes.addPurchaseFa,
            name: 'addPurchaseFa',
            builder: (context, state) => const AddPurchaseFaPage(),
          ),
          GoRoute(
            path: '${AppRoutes.editPurchaseFa}/:batchId',
            name: 'editPurchaseFa',
            builder: (context, state) => AddPurchaseFaPage(
              batchId: state.pathParameters['batchId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.addPurchase,
            name: 'addPurchase',
            builder: (context, state) => const AddPurchasePage(),
          ),
          GoRoute(
            path: '${AppRoutes.editPurchase}/:billId',
            name: 'editPurchase',
            builder: (context, state) => AddPurchasePage(
              billId: state.pathParameters['billId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.addPurchaseOrder,
            name: 'addPurchaseOrder',
            builder: (context, state) => const AddPurchaseOrderPage(),
          ),
          GoRoute(
            path: '${AppRoutes.editPurchaseOrder}/:orderId',
            name: 'editPurchaseOrder',
            builder: (context, state) => AddPurchaseOrderPage(
              orderId: state.pathParameters['orderId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.addExpense,
            name: 'addExpense',
            builder: (context, state) => const AddExpensePage(),
          ),
          GoRoute(
            path: '${AppRoutes.editExpense}/:expenseId',
            name: 'editExpense',
            builder: (context, state) => AddExpensePage(
              expenseId: state.pathParameters['expenseId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.reports,
            builder: (context, state) => const ReportsPage(),
          ),
          GoRoute(
            path: AppRoutes.reportsDashboard,
            builder: (context, state) => const MobileDashboardPage(),
          ),
          GoRoute(
            path: AppRoutes.reportsSales,
            redirect: (context, state) => AppRoutes.reports,
          ),
          GoRoute(
            path: AppRoutes.reportsPurchase,
            redirect: (context, state) => AppRoutes.reports,
          ),
          GoRoute(
            path: AppRoutes.reportsStock,
            redirect: (context, state) => AppRoutes.reportsStockSummary,
          ),
          GoRoute(
            path: AppRoutes.reportsStockSummary,
            builder: (context, state) => MobileStockSummaryScreen(
              initialStockFilter:
                  StockSummaryMobileFilters.stockFilterFromQuery(
                    state.uri.queryParameters['stock'],
                  ),
            ),
          ),
          GoRoute(
            path: AppRoutes.reportsItemDetail,
            builder: (context, state) => const MobileItemDetailReportScreen(),
          ),
          GoRoute(
            path: AppRoutes.reportsParty,
            redirect: (context, state) => AppRoutes.reports,
          ),
          GoRoute(
            path: AppRoutes.reportsGst,
            redirect: (context, state) => AppRoutes.reports,
          ),
          GoRoute(
            path: AppRoutes.collaboration,
            redirect: (_, _) => AppRoutes.collaborationSyncShare,
          ),
          GoRoute(
            path: AppRoutes.collaborationSyncShare,
            builder: (context, state) => const SyncSharePage(),
          ),
          GoRoute(
            path: AppRoutes.utilities,
            redirect: (_, _) => AppRoutes.utilitiesImportData,
          ),
          GoRoute(
            path: AppRoutes.utilitiesImportData,
            builder: (context, state) => const ImportDataPage(),
          ),
          GoRoute(
            path: AppRoutes.utilitiesImportItems,
            builder: (context, state) => const ImportItemsPage(),
          ),
          GoRoute(
            path: AppRoutes.utilitiesImportServices,
            builder: (context, state) => const ImportDataPage(
              focus: ImportFocus.services,
              autoOpen: ImportCatalogKind.services,
            ),
          ),
          GoRoute(
            path: AppRoutes.utilitiesImportCategories,
            builder: (context, state) => const ImportDataPage(
              focus: ImportFocus.services,
              autoOpen: ImportCatalogKind.categories,
            ),
          ),
          GoRoute(
            path: AppRoutes.utilitiesImportBrands,
            builder: (context, state) => const ImportDataPage(
              focus: ImportFocus.services,
              autoOpen: ImportCatalogKind.brands,
            ),
          ),
          GoRoute(
            path: AppRoutes.utilitiesImportUnits,
            builder: (context, state) => const ImportDataPage(
              focus: ImportFocus.services,
              autoOpen: ImportCatalogKind.units,
            ),
          ),
          GoRoute(
            path: AppRoutes.utilitiesExportItems,
            builder: (context, state) => const ExportItemsPage(),
          ),
          GoRoute(
            path: AppRoutes.utilitiesImportParties,
            builder: (context, state) => const ImportPartiesPage(),
          ),
          GoRoute(
            path: AppRoutes.utilitiesAddItemsBarcode,
            builder: (context, state) => const AddItemsBarcodeScreen(),
          ),
          GoRoute(
            path: AppRoutes.utilitiesBulkUpdateItems,
            builder: (context, state) => const BulkUpdateItemsPage(),
          ),
          GoRoute(
            path: AppRoutes.utilitiesBarcodeGenerator,
            builder: (context, state) => const BarcodeGeneratorPage(),
          ),
          GoRoute(
            path: AppRoutes.utilitiesRecycleBin,
            builder: (context, state) => const RecycleBinPage(),
          ),
          GoRoute(
            path: AppRoutes.otherProducts,
            builder: (context, state) => const OtherProductsPage(),
          ),
          GoRoute(
            path: AppRoutes.developer,
            redirect: (_, _) =>
                _developerRedirect() ?? AppRoutes.developerComponents,
          ),
          GoRoute(
            path: AppRoutes.developerComponents,
            redirect: (_, _) => _developerRedirect(),
            builder: (context, state) => const DeveloperComponentsPage(),
          ),
          GoRoute(
            path: AppRoutes.developerComponentsTableFilters,
            redirect: (_, _) => _developerRedirect(),
            builder: (context, state) => const TableFiltersPlaygroundPage(),
          ),
          GoRoute(
            path: AppRoutes.developerDiagnostics,
            redirect: (_, _) => _developerRedirect(),
            builder: (context, state) => const DiagnosticsPage(),
          ),
          for (final item in DeveloperSubRoutes.items)
            if (item.route != AppRoutes.developerComponentsTableFilters)
              GoRoute(
                path: item.route,
                redirect: (_, _) => _developerRedirect(),
                builder: (context, state) => DeveloperComponentPlaceholderPage(
                  title: item.label,
                ),
              ),
          ShellRoute(
            builder: settingsShell,
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                redirect: (context, state) => AppPlatform.current.isMobile
                    ? AppRoutes.settingsMenu
                    : AppRoutes.settingsGeneral,
              ),
              GoRoute(
                path: AppRoutes.settingsMenu,
                pageBuilder: _settingsSectionPage,
              ),
              GoRoute(
                path: '/settings/users',
                redirect: (context, state) => AppRoutes.settingsPreferences,
              ),
              GoRoute(
                path: '/settings/invoice-templates',
                redirect: (context, state) => AppRoutes.settingsPreferences,
              ),
              GoRoute(
                path: '/settings/whatsapp',
                redirect: (context, state) =>
                    AppRoutes.settingsTab(SettingsTab.transactionMessages.id),
              ),
              GoRoute(
                path: AppRoutes.settingsGeneral,
                pageBuilder: _settingsSectionPage,
              ),
              GoRoute(
                path: AppRoutes.settingsTransaction,
                pageBuilder: _settingsSectionPage,
              ),
              GoRoute(
                path: AppRoutes.settingsTaxes,
                pageBuilder: _settingsSectionPage,
              ),
              GoRoute(
                path: AppRoutes.settingsParty,
                pageBuilder: _settingsSectionPage,
              ),
              GoRoute(
                path: AppRoutes.settingsServiceReminders,
                pageBuilder: _settingsSectionPage,
              ),
              GoRoute(
                path: AppRoutes.settingsAccounting,
                pageBuilder: _settingsSectionPage,
              ),
              GoRoute(
                path: AppRoutes.settingsMultiCurrency,
                pageBuilder: _settingsSectionPage,
              ),
              GoRoute(
                path: AppRoutes.settingsPreferences,
                pageBuilder: _settingsSectionPage,
              ),
              GoRoute(
                path: AppRoutes.settingsPrint,
                pageBuilder: _settingsSectionPage,
                // Ask before leaving with print changes that were not applied.
                onExit: (context, _) => confirmLeavePrintSettings(context),
              ),
              GoRoute(
                path: AppRoutes.settingsTransactionMessages,
                pageBuilder: _settingsSectionPage,
              ),
              GoRoute(
                path: AppRoutes.settingsBackup,
                pageBuilder: _settingsSectionPage,
              ),
              GoRoute(
                path: AppRoutes.settingsIntegrationsNazdikwala,
                pageBuilder: _settingsSectionPage,
              ),
              GoRoute(
                path: AppRoutes.itemsSettings,
                pageBuilder: _settingsSectionPage,
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.settingsNotifications,
            builder: (context, state) =>
                const MobileNotificationSettingsScreen(),
          ),
          GoRoute(
            path: AppRoutes.settingsReports,
            builder: (context, state) => const MobileReportsHubScreen(),
            routes: [
              GoRoute(
                path: ':groupId',
                builder: (context, state) => MobileReportGroupScreen(
                  groupId: state.pathParameters['groupId']!,
                ),
                routes: [
                  GoRoute(
                    path: ':subsectionId',
                    builder: (context, state) => MobileReportSubsectionScreen(
                      groupId: state.pathParameters['groupId']!,
                      subsectionId: state.pathParameters['subsectionId']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.plansPricing,
            builder: (context, state) => const PlansPricingPage(),
            routes: [
              GoRoute(
                path: 'review',
                builder: (context, state) => const ReviewOrderSummaryPage(),
              ),
              GoRoute(
                path: 'payment-processing',
                builder: (context, state) => const PaymentProcessingPage(),
              ),
              GoRoute(
                path: 'payment-success',
                builder: (context, state) => const PaymentSuccessPage(),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.referAndEarn,
            builder: (context, state) => const ReferAndEarnPage(),
          ),
          GoRoute(
            path: AppRoutes.drive,
            builder: (context, state) => const DrivePage(),
          ),
          GoRoute(
            path: AppRoutes.saleScreen,
            builder: (context, state) => const SaleScreenEntryPage(),
          ),
          GoRoute(
            path: AppRoutes.editProfile,
            builder: (context, state) => const EditProfilePage(),
          ),
          GoRoute(
            path: AppRoutes.userProfile,
            builder: (context, state) => const UserProfilePage(),
          ),
        ],
      ),
    ],
  );
}

/// Developer tooling is hidden from store (mobile release) builds.
String? _developerRedirect() =>
    AppConfig.lockedDownRelease ? AppRoutes.home : null;

/// Bridges Riverpod auth and company session changes into a [Listenable].
class RouterRefreshListenable extends ChangeNotifier {
  RouterRefreshListenable(Ref ref) {
    ref
      ..listen<AuthState>(authProvider, (_, _) => notifyListeners())
      ..listen<CompanySession?>(companySessionProvider, (_, _) {
        notifyListeners();
      })
      ..listen(partySettingsProvider, (_, _) => notifyListeners())
      ..listen(accountEntitlementsProvider, (_, _) => notifyListeners());
  }
}
