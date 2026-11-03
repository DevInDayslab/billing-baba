import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/features/dashboard/models/quick_create_action.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/application/license_action_guard.dart';
import 'package:billing_baba/features/purchases/presentation/desktop/widgets/payment_out_dialog.dart';
import 'package:billing_baba/features/sales/application/sale_document_form_provider.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/models/sale_document_model.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:billing_baba/features/sale_screen/application/sale_create_route_redirect.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/payment_in_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Launches a quick-create action (shared by menu clicks and keyboard shortcuts).
void executeQuickCreate(
  BuildContext context,
  WidgetRef ref,
  QuickCreateAction action,
) {
  if (ref.read(isDemoExperienceProvider)) {
    unawaited(LicenseActionGuard(ref).ensureLicensed(context));
    return;
  }

  switch (action.type) {
    case QuickCreateActionType.routePush:
      context.push(action.route!);
    case QuickCreateActionType.routeGo:
      context.go(action.route!);
    case QuickCreateActionType.paymentInDialog:
      if (AppPlatform.current.isMobile) {
        context.push(AppRoutes.addPaymentIn);
      } else {
        showPaymentInDialog(context);
      }
    case QuickCreateActionType.paymentOutDialog:
      if (AppPlatform.current.isMobile) {
        context.push(AppRoutes.addPaymentOut);
      } else {
        showPaymentOutDialog(context);
      }
    case QuickCreateActionType.proformaForm:
      final createUi = ref.read(saleTransactionCreateUiProvider);
      if (AppPlatform.current.isDesktop &&
          createUi == SaleTransactionCreateUi.saleScreen) {
        context.go(
          saleScreenLocationForOrderType(SaleScreenOrderType.proforma),
        );
        break;
      }
      context.go(AppRoutes.saleProformaInvoice);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref
            .read(saleDocumentFormProvider(SaleDocumentType.proforma).notifier)
            .openForm();
      });
  }
}
