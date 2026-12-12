import 'package:billing_baba/features/referral/application/referral_providers.dart';
import 'package:billing_baba/features/referral/domain/referral_overview.dart';
import 'package:billing_baba/features/referral/presentation/refer_and_earn_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ReferralOverview _overview({
  bool canEnterCode = false,
  bool joined = false,
  List<Map<String, dynamic>> history = const [],
}) {
  return ReferralOverview.fromJson({
    'code': 'BB7K2M9X',
    'rewardDays': 30,
    'enabled': true,
    'canEnterCode': canEnterCode,
    'joinedWithCode': joined,
    'shareText': 'Use my code BB7K2M9X',
    'stats': {
      'referred': 3,
      'purchased': 2,
      'daysEarned': 30,
      'daysWaiting': 30,
    },
    'history': history,
  });
}

Future<void> _pump(
  WidgetTester tester,
  ReferralOverview overview, {
  Size size = const Size(420, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        referralOverviewProvider.overrideWith((ref) async => overview),
      ],
      child: const MaterialApp(home: ReferAndEarnPage()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('ReferralOverview.fromJson', () {
    test('parses stats and history', () {
      final o = _overview(
        history: [
          {
            'id': 'a',
            'who': 'Riya (••3210)',
            'status': 'purchased',
            'rewardDays': 30,
            'rewardState': 'applied',
            'signedUpAt': '2026-12-01T10:00:00.000Z',
            'purchasedAt': '2026-12-02T10:00:00.000Z',
          },
        ],
      );
      expect(o.code, 'BB7K2M9X');
      expect(o.stats.daysWaiting, 30);
      expect(o.history.single.isPurchased, isTrue);
      expect(o.history.single.who, 'Riya (••3210)');
    });

    test('tolerates a minimal response', () {
      final o = ReferralOverview.fromJson({'code': 'BBAAAAAA'});
      expect(o.rewardDays, 30);
      expect(o.canEnterCode, isFalse);
      expect(o.history, isEmpty);
    });
  });

  group('ReferAndEarnPage', () {
    testWidgets('shows the code, stats and how it works', (tester) async {
      await _pump(tester, _overview());
      expect(find.text('BB7K2M9X'), findsOneWidget);
      expect(find.text('Share invite'), findsOneWidget);
      expect(find.text('Friends joined'), findsOneWidget);
      expect(find.text('How it works'), findsOneWidget);
      expect(find.text('Got a friend’s code?'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('offers code entry only when the server allows it', (
      tester,
    ) async {
      await _pump(tester, _overview(canEnterCode: true));
      await tester.scrollUntilVisible(
        find.text('Got a friend’s code?'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Apply'), findsOneWidget);
    });

    testWidgets('shows the joined notice instead of the entry box', (
      tester,
    ) async {
      await _pump(tester, _overview(joined: true));
      await tester.scrollUntilVisible(
        find.textContaining('You joined Billing Baba'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Apply'), findsNothing);
    });

    testWidgets('lists referrals with their reward state', (tester) async {
      await _pump(
        tester,
        _overview(
          history: [
            {
              'id': '1',
              'who': 'Asha (••1111)',
              'status': 'purchased',
              'rewardDays': 30,
              'rewardState': 'banked',
              'signedUpAt': '2026-12-01T10:00:00.000Z',
              'purchasedAt': '2026-12-02T10:00:00.000Z',
            },
            {
              'id': '2',
              'who': 'Ravi (••2222)',
              'status': 'signed_up',
              'rewardDays': 0,
              'rewardState': 'none',
              'signedUpAt': '2026-12-03T10:00:00.000Z',
            },
          ],
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Asha (••1111)'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('coming at next purchase'), findsOneWidget);
      expect(find.text('Joined'), findsOneWidget);
      expect(find.text('Bought a licence'), findsWidgets);
    });

    testWidgets('fits a wide window side by side without scrolling', (
      tester,
    ) async {
      await _pump(tester, _overview(), size: const Size(1280, 800));
      expect(
        tester.getCenter(find.text('Share invite')).dx,
        greaterThan(tester.getCenter(find.text('BB7K2M9X')).dx),
      );
      expect(
        tester.getTopLeft(find.text('Your referrals')).dy,
        tester.getTopLeft(find.text('How it works')).dy,
      );
      final scroll = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      expect(scroll.position.maxScrollExtent, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lays out on a wide window without overflow', (tester) async {
      await _pump(
        tester,
        _overview(canEnterCode: true),
        size: const Size(1280, 900),
      );
      expect(find.text('BB7K2M9X'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
