import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/routing/app_navigator_key.dart';
import 'package:billing_baba/core/routing/app_router.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/app_update/application/update_controller.dart';
import 'package:billing_baba/features/app_update/application/update_state.dart';
import 'package:billing_baba/features/app_update/presentation/app_update_coordinator.dart';
import 'package:billing_baba/features/app_update/presentation/update_dialog.dart';
import 'package:billing_baba/features/app_update/presentation/update_notice_dialog.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'update_test_helpers.dart';

class _OutdatedController extends UpdateController {
  _OutdatedController({required this.forced});

  final bool forced;
  int checks = 0;

  @override
  Future<void> checkAutomatically() async {
    checks++;
    state = UpdateState(
      status: UpdateStatus.updateAvailable,
      updateInfo: sampleUpdateInfo(forceUpdate: forced),
      isForced: forced,
    );
  }
}

GoRouter _router(String initialLocation) {
  Widget page(String label) => Scaffold(body: Text(label));
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    routes: [
      GoRoute(path: AppRoutes.splash, builder: (_, _) => page('splash')),
      GoRoute(path: AppRoutes.login, builder: (_, _) => page('login')),
      GoRoute(path: AppRoutes.about, builder: (_, _) => page('about')),
    ],
  );
}

Future<_OutdatedController> _pump(
  WidgetTester tester,
  GoRouter router, {
  required bool forced,
}) async {
  final controller = _OutdatedController(forced: forced);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appRouterProvider.overrideWithValue(router),
        authProvider.overrideWithValue(
          const AuthState(status: AuthStatus.unauthenticated),
        ),
        updateControllerProvider.overrideWith(() => controller),
      ],
      child: AppUpdateCoordinator(
        child: MaterialApp.router(routerConfig: router),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'WEBSITE_URL=http://127.0.0.1\n');
  });

  setUp(() {
    loadUpdateEnv(manifestUrl: 'https://updates.example.com/version.json');
  });

  tearDown(AppConfig.resetUpdateManifestOverridesForTest);

  testWidgets('signed out: checks on launch, shows notice then update dialog', (
    tester,
  ) async {
    final controller = await _pump(
      tester,
      _router(AppRoutes.login),
      forced: false,
    );

    expect(controller.checks, 1);
    expect(find.text('You are not on the latest version'), findsOneWidget);
    expect(find.byType(UpdateDialog), findsNothing);

    await tester.tap(find.text('Update now'));
    await tester.pumpAndSettle();

    expect(find.byType(UpdateNoticeDialog), findsNothing);
    expect(find.byType(UpdateDialog), findsOneWidget);
  });

  testWidgets('waits for the splash screen before prompting', (tester) async {
    final router = _router(AppRoutes.splash);
    await _pump(tester, router, forced: false);
    expect(find.byType(UpdateNoticeDialog), findsNothing);

    router.go(AppRoutes.login);
    await tester.pumpAndSettle();
    expect(find.byType(UpdateNoticeDialog), findsOneWidget);
  });

  testWidgets('optional update stays dismissed after Later', (tester) async {
    final router = _router(AppRoutes.login);
    await _pump(tester, router, forced: false);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    router.go(AppRoutes.about);
    await tester.pumpAndSettle();

    expect(find.byType(UpdateNoticeDialog), findsNothing);
    expect(find.byType(UpdateDialog), findsNothing);
  });

  testWidgets('prompt discarded by navigation is shown again', (tester) async {
    final router = _router(AppRoutes.login);
    await _pump(tester, router, forced: false);

    router.go(AppRoutes.about);
    await tester.pumpAndSettle();

    expect(find.text('about'), findsOneWidget);
    expect(find.byType(UpdateNoticeDialog), findsOneWidget);
  });

  testWidgets('forced update cannot be escaped', (tester) async {
    final router = _router(AppRoutes.login);
    await _pump(tester, router, forced: true);

    expect(find.text('Later'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(UpdateNoticeDialog), findsOneWidget);

    await tester.tap(find.text('Update now'));
    await tester.pumpAndSettle();
    expect(find.byType(UpdateDialog), findsOneWidget);

    router.go(AppRoutes.about);
    await tester.pumpAndSettle();
    expect(
      find.byType(UpdateDialog).evaluate().length +
          find.byType(UpdateNoticeDialog).evaluate().length,
      1,
    );
  });

  testWidgets('no check or prompt when updates are not configured', (
    tester,
  ) async {
    loadUpdateEnv(manifestUrl: '');
    final controller = await _pump(
      tester,
      _router(AppRoutes.login),
      forced: true,
    );

    expect(controller.checks, 0);
    expect(find.byType(UpdateNoticeDialog), findsNothing);
  });
}
