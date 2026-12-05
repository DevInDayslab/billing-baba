import 'dart:async';

import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/logging/logging_service.dart';
import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/subscription/application/apple/apple_iap_service.dart';
import 'package:billing_baba/features/subscription/application/current_subscription_provider.dart';
import 'package:billing_baba/features/subscription/application/plans_pricing_view_provider.dart';
import 'package:billing_baba/features/subscription/application/purchase_history_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_plans_provider.dart';
import 'package:billing_baba/features/subscription/data/apple/apple_store_gateway.dart';
import 'package:billing_baba/features/subscription/data/apple/apple_subscription_api.dart';
import 'package:billing_baba/features/subscription/data/subscription_api.dart';
import 'package:billing_baba/shared/utils/jwt_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

final appleStoreGatewayProvider = Provider<AppleStoreGateway>(
  (ref) => StoreKitGateway(),
);

/// Re-reads everything subscription-related from the backend.
Future<void> refreshSubscriptionFromServer(Ref ref) async {
  ref
    ..invalidate(currentSubscriptionStateProvider)
    ..invalidate(purchaseHistoryStateProvider)
    ..invalidate(subscriptionPlansProvider)
    ..invalidate(plansPricingViewProvider);
  await ref.read(accountEntitlementsProvider.notifier).refresh();
}

final appleIapServiceProvider = Provider<AppleIapService>((ref) {
  final service = AppleIapService(
    gateway: ref.watch(appleStoreGatewayProvider),
    apiLoader: () async {
      final client = await ref.read(apiClientProvider.future);
      return AppleSubscriptionApi(client.dio);
    },
    accountToken: () async {
      final storage = await ref.read(storageServiceProvider.future);
      final token = await storage.readSecure(StorageKeys.accessToken);
      return JwtUtils.accountId(token)?.toLowerCase();
    },
    onEntitlementChanged: () => refreshSubscriptionFromServer(ref),
    log: LoggingService.instance.warn,
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Starts the StoreKit transaction listener on iOS (no-op elsewhere) and
/// settles unfinished transactions whenever an account signs in. Watched from
/// the app root so renewals, ask-to-buy approvals and interrupted purchases are
/// processed even when no purchase screen is open.
final appleIapBootstrapProvider = Provider<void>((ref) {
  if (!AppConfig.useAppleBilling) return;
  final service = ref.watch(appleIapServiceProvider)..start();
  ref.listen(
    authProvider.select((auth) => auth.session?.user.id),
    (_, accountId) {
      if (accountId != null) unawaited(service.syncPending());
    },
    fireImmediately: true,
  );
});

/// Apple products (StoreKit-localized price/title) keyed by catalog plan id.
/// Product ids come from the backend (`appleProductId` on `GET /plans`), so
/// they always match the server's configuration.
final applePlanProductsProvider =
    FutureProvider.autoDispose<Map<String, ProductDetails>>(
      (ref) async {
        if (!AppConfig.useAppleBilling) return const {};
        final client = await ref.read(apiClientProvider.future);
        final plans = await SubscriptionApi(client.dio).fetchPlans();
        final idByPlan = <String, String>{
          for (final plan in plans)
            if (plan.appleProductId != null && plan.isActive)
              plan.id: plan.appleProductId!,
        };
        if (idByPlan.isEmpty) return const {};
        final products = await ref
            .read(appleIapServiceProvider)
            .loadProducts(idByPlan.values.toSet());
        final byProductId = {for (final p in products) p.id: p};
        return {
          for (final entry in idByPlan.entries)
            if (byProductId[entry.value] != null)
              entry.key: byProductId[entry.value]!,
        };
      },
      // Surface App Store failures at once. Riverpod's automatic retry keeps the
      // provider "loading", which left prices stuck on "…"; the UI offers a
      // manual "Try again" instead.
      retry: (retryCount, error) => null,
    );
