import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/providers/cold_start_warm_provider.dart';
import 'package:billing_baba/core/routing/app_router.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/sync/application/sync_engine_lifecycle_provider.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/presentation/login_page.dart';
import 'package:billing_baba/features/collaboration/application/company_session_bootstrap_provider.dart';
import 'package:billing_baba/features/settings/presentation/public_about_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'update_test_helpers.dart';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'WEBSITE_URL=http://127.0.0.1\n');
  });

  setUp(() => loadUpdateEnv(manifestUrl: ''));

  tearDown(AppConfig.resetUpdateManifestOverridesForTest);

  testWidgets('signed out users reach About and nothing else', (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // The login page trips a debug-only ListTile paint warning unrelated to
    // routing; let every other error fail the test.
    final reportError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().startsWith('ListTile background')) {
        return;
      }
      reportError?.call(details);
    };

    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWithValue(
          const AuthState(status: AuthStatus.unauthenticated),
        ),
        companySessionBootstrapProvider.overrideWithValue(null),
        coldStartWarmProvider.overrideWithValue(null),
        syncEngineLifecycleProvider.overrideWithValue(null),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);
    String location() => router.routerDelegate.currentConfiguration.uri.path;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(location(), AppRoutes.login);

    await tester.tap(find.text('About & updates'));
    await tester.pumpAndSettle();
    expect(location(), AppRoutes.about);
    expect(find.byType(PublicAboutPage), findsOneWidget);

    router.go(AppRoutes.settingsPreferences);
    await tester.pumpAndSettle();
    expect(location(), AppRoutes.login);

    router.go(AppRoutes.about);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    FlutterError.onError = reportError;
  });
}
