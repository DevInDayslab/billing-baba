import 'package:billing_baba/core/providers/connectivity_provider.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:billing_baba/features/licensing/domain/license_required_exception.dart';
import 'package:billing_baba/features/licensing/domain/offline_licence_policy.dart';
import 'package:billing_baba/features/licensing/presentation/license_required_ui.dart';
import 'package:billing_baba/features/licensing/presentation/offline_licence_banner.dart';
import 'package:billing_baba/shared/widgets/offline_required_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedOfflineState extends OfflineLicenceStateNotifier {
  _FixedOfflineState(this.value);

  final OfflineLicenceState value;

  @override
  OfflineLicenceState build() => value;
}

class _FixedConnectivity extends NetworkConnectivityNotifier {
  _FixedConnectivity(this.value);

  final bool value;

  @override
  bool build() => value;
}

Widget _app(Widget child, {required List<Object> overrides}) => ProviderScope(
  overrides: overrides.cast(),
  child: MaterialApp(home: Scaffold(body: child)),
);

void main() {
  group('copy', () {
    test('warning, plural and singular', () {
      expect(
        offlineWarningMessage(
          const LicenceWarning(daysOffline: 15, daysLeft: 3),
        ),
        "You've been offline for 15 days. Connect to the internet within 3 days to keep billing.",
      );
      expect(
        offlineWarningMessage(
          const LicenceWarning(daysOffline: 16, daysLeft: 1),
        ),
        "You've been offline for 16 days. Connect to the internet within 1 day to keep billing.",
      );
    });

    test('read-only reasons', () {
      expect(
        offlineReadOnlyMessage(ReadOnlyReason.offlineTooLong),
        'Read-only: connect to the internet to confirm your plan. Your data is safe and you can still view everything.',
      );
      expect(
        offlineReadOnlyMessage(ReadOnlyReason.notVerified),
        'Read-only: connect to the internet to confirm your plan. Your data is safe and you can still view everything.',
      );
      expect(
        offlineReadOnlyMessage(ReadOnlyReason.planEnded),
        'Your plan has ended. Connect to the internet to renew.',
      );
      expect(
        offlineReadOnlyMessage(ReadOnlyReason.clockMovedBack),
        'Your device date looks wrong. Connect to the internet to continue billing.',
      );
    });
  });

  group('OfflineLicenceBanner', () {
    testWidgets('shows the warning', (tester) async {
      await tester.pumpWidget(
        _app(
          const OfflineLicenceBanner(),
          overrides: [
            offlineLicenceStateProvider.overrideWith(
              () => _FixedOfflineState(
                const LicenceWarning(daysOffline: 15, daysLeft: 3),
              ),
            ),
          ],
        ),
      );
      expect(
        find.text(
          "You've been offline for 15 days. Connect to the internet within 3 days to keep billing.",
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows the read-only reason', (tester) async {
      await tester.pumpWidget(
        _app(
          const OfflineLicenceBanner(),
          overrides: [
            offlineLicenceStateProvider.overrideWith(
              () => _FixedOfflineState(
                const LicenceReadOnly(ReadOnlyReason.planEnded),
              ),
            ),
          ],
        ),
      );
      expect(
        find.text('Your plan has ended. Connect to the internet to renew.'),
        findsOneWidget,
      );
    });

    testWidgets('shows nothing when full', (tester) async {
      await tester.pumpWidget(
        _app(
          const OfflineLicenceBanner(),
          overrides: [
            offlineLicenceStateProvider.overrideWith(
              () => _FixedOfflineState(const LicenceFull()),
            ),
          ],
        ),
      );
      expect(find.byType(Text), findsNothing);
    });
  });

  group('OfflineRequiredNotice', () {
    testWidgets('offline shows the notice instead of the screen', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const OfflineRequiredNotice(feature: 'Drive', child: Text('files')),
          overrides: [
            networkConnectivityProvider.overrideWith(
              () => _FixedConnectivity(false),
            ),
          ],
        ),
      );
      expect(
        find.text("You're offline. Drive needs an internet connection."),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('files'), findsNothing);
    });

    testWidgets('online shows the screen', (tester) async {
      await tester.pumpWidget(
        _app(
          const OfflineRequiredNotice(feature: 'Drive', child: Text('files')),
          overrides: [
            networkConnectivityProvider.overrideWith(
              () => _FixedConnectivity(true),
            ),
          ],
        ),
      );
      expect(find.text('files'), findsOneWidget);
    });
  });

  testWidgets('blocked write while offline read-only shows the connect dialog', (
    tester,
  ) async {
    LicenseMutationGate.instance.setOfflineReadOnly(
      ReadOnlyReason.offlineTooLong,
    );
    addTearDown(() => LicenseMutationGate.instance.setOfflineReadOnly(null));

    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => presentSubscriptionRequiredForError(
              context,
              LicenseRequiredException(),
            ),
            child: const Text('save'),
          ),
        ),
        overrides: const [],
      ),
    );
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Read-only: connect to the internet to confirm your plan. Your data is safe and you can still view everything.',
      ),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(find.textContaining('Subscribe'), findsNothing);
  });

  testWidgets('blocked write reported as a message also shows the dialog', (
    tester,
  ) async {
    LicenseMutationGate.instance.setOfflineReadOnly(ReadOnlyReason.planEnded);
    addTearDown(() => LicenseMutationGate.instance.setOfflineReadOnly(null));

    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => presentSubscriptionRequiredForMessage(
              context,
              LicenseRequiredException.defaultMessage,
            ),
            child: const Text('save'),
          ),
        ),
        overrides: const [],
      ),
    );
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();

    expect(
      find.text('Your plan has ended. Connect to the internet to renew.'),
      findsOneWidget,
    );
  });

  group('MobileLicenceBannerLayout', () {
    Widget host(OfflineLicenceState state) => ProviderScope(
      overrides: [
        offlineLicenceStateProvider.overrideWith(
          () => _FixedOfflineState(state),
        ),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(padding: EdgeInsets.only(top: 24)),
          child: MobileLicenceBannerLayout(
            child: Builder(
              builder: (context) =>
                  Text('top=${MediaQuery.paddingOf(context).top}'),
            ),
          ),
        ),
      ),
    );

    testWidgets('no banner: page keeps its own top inset, no extra strip', (
      tester,
    ) async {
      await tester.pumpWidget(host(const LicenceFull()));
      expect(find.text('top=24.0'), findsOneWidget);
      expect(find.byType(SafeArea), findsNothing);
    });

    testWidgets('banner shown: page no longer pads the top again', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(const LicenceReadOnly(ReadOnlyReason.offlineTooLong)),
      );
      expect(find.text('top=0.0'), findsOneWidget);
      expect(find.byType(OfflineLicenceBanner), findsOneWidget);
    });
  });
}
