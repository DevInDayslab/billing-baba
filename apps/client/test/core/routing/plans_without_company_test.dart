import 'dart:async';

import 'package:billing_baba/core/routing/app_router.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/plans_pricing/presentation/standalone_plans_frame.dart';
import 'package:billing_baba/features/subscription/application/plans_pricing_mapper.dart';
import 'package:billing_baba/features/subscription/application/plans_pricing_view_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoCompanyAuth extends Auth {
  @override
  AuthState build() =>
      const AuthState(status: AuthStatus.needsBusinessSelection);
}

class _LoadingPlans extends PlansPricingView {
  @override
  Future<PlansPricingViewData> build() =>
      Completer<PlansPricingViewData>().future;
}

void main() {
  setUpAll(() => dotenv.loadFromString(envString: 'FILE_LOGGING=false'));

  testWidgets('an account without a company can open Plans', (tester) async {
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(_NoCompanyAuth.new),
        plansPricingViewProvider.overrideWith(_LoadingPlans.new),
      ],
    );
    addTearDown(container.dispose);

    final router = container.read(appRouterProvider)
      ..go(AppRoutes.plansPricing);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      AppRoutes.plansPricing,
    );
    expect(find.byType(StandalonePlansFrame), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
  });
}
