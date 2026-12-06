import 'package:billing_baba/features/licensing/domain/offline_licence_policy.dart';
import 'package:billing_baba/features/licensing/domain/signed_licence.dart';
import 'package:flutter_test/flutter_test.dart';

final t = DateTime.utc(2026, 12, 5, 10);

SignedLicence licence({
  bool licensed = true,
  DateTime? expiresAt,
  bool noExpiry = false,
  DateTime? verifiedAt,
  bool enforced = true,
}) => SignedLicence(
  token: 'x',
  accountId: 'acc-1',
  licensed: licensed,
  plan: 'pro',
  expiresAt: noExpiry ? null : (expiresAt ?? t.add(const Duration(days: 365))),
  verifiedAt: verifiedAt ?? t,
  enforced: enforced,
  maxOfflineDays: 14,
  graceDays: 3,
);

OfflineLicenceState at(
  Duration elapsed, {
  SignedLicence? lic,
  DateTime? deviceTimeAtVerify,
  DateTime? latestSeen,
  bool noLicence = false,
}) {
  final verifyDevice = deviceTimeAtVerify ?? t;
  return evaluateOfflineLicence(
    licence: noLicence ? null : (lic ?? licence()),
    deviceTimeAtVerify: verifyDevice,
    latestSeen: latestSeen ?? verifyDevice,
    now: verifyDevice.add(elapsed),
  );
}

void main() {
  group('offline time', () {
    test('full right after the check and just before 14 days', () {
      expect(at(Duration.zero), isA<LicenceFull>());
      expect(at(const Duration(days: 13, hours: 23)), isA<LicenceFull>());
    });

    test('warning from exactly 14 days with 3 days left', () {
      final s = at(const Duration(days: 14));
      expect(s, isA<LicenceWarning>());
      s as LicenceWarning;
      expect(s.daysOffline, 14);
      expect(s.daysLeft, 3);
    });

    test('warning at 16.5 days has 1 day left', () {
      final s = at(const Duration(days: 16, hours: 12)) as LicenceWarning;
      expect(s.daysOffline, 16);
      expect(s.daysLeft, 1);
    });

    test('read-only from exactly 17 days (day 18)', () {
      expect(
        at(const Duration(days: 17)),
        const LicenceReadOnly(ReadOnlyReason.offlineTooLong),
      );
      expect(
        at(const Duration(days: 30)),
        const LicenceReadOnly(ReadOnlyReason.offlineTooLong),
      );
    });

    test('emergency switch off skips the offline limit', () {
      expect(
        at(const Duration(days: 30), lic: licence(enforced: false)),
        isA<LicenceFull>(),
      );
    });
  });

  group('plan end', () {
    final ends = t.add(const Duration(days: 2));

    test('full one minute before the end', () {
      expect(
        at(
          const Duration(days: 2) - const Duration(minutes: 1),
          lic: licence(expiresAt: ends),
        ),
        isA<LicenceFull>(),
      );
    });

    test('read-only one minute after the end, no grace', () {
      expect(
        at(
          const Duration(days: 2, minutes: 1),
          lic: licence(expiresAt: ends),
        ),
        const LicenceReadOnly(ReadOnlyReason.planEnded),
      );
    });

    test('plan end wins over the offline warning', () {
      expect(
        at(
          const Duration(days: 15),
          lic: licence(expiresAt: t.add(const Duration(days: 14, hours: 1))),
        ),
        const LicenceReadOnly(ReadOnlyReason.planEnded),
      );
    });

    test('unlicensed token is read-only', () {
      expect(
        at(Duration.zero, lic: licence(licensed: false)),
        const LicenceReadOnly(ReadOnlyReason.planEnded),
      );
    });

    test('no end date never ends', () {
      expect(
        at(const Duration(days: 5), lic: licence(noExpiry: true)),
        isA<LicenceFull>(),
      );
    });

    test('device clock 5 minutes behind the server uses server time', () {
      // Check happened at server time t, device clock showed t - 5 min.
      final lic = licence(expiresAt: t.add(const Duration(days: 1)));
      final deviceAtVerify = t.subtract(const Duration(minutes: 5));
      // Device shows t+1d-6min => server time t+1d-1min: still valid.
      expect(
        at(
          const Duration(days: 1, minutes: -1),
          lic: lic,
          deviceTimeAtVerify: deviceAtVerify,
        ),
        isA<LicenceFull>(),
      );
      // Device shows t+1d-4min => server time t+1d+1min: ended.
      expect(
        at(
          const Duration(days: 1, minutes: 1),
          lic: lic,
          deviceTimeAtVerify: deviceAtVerify,
        ),
        const LicenceReadOnly(ReadOnlyReason.planEnded),
      );
    });
  });

  group('clock', () {
    test('clock moved back before the latest seen time', () {
      expect(
        evaluateOfflineLicence(
          licence: licence(),
          deviceTimeAtVerify: t,
          latestSeen: t.add(const Duration(days: 5)),
          now: t.add(const Duration(days: 3)),
        ),
        const LicenceReadOnly(ReadOnlyReason.clockMovedBack),
      );
    });

    test('small drift within tolerance is ignored', () {
      expect(
        evaluateOfflineLicence(
          licence: licence(),
          deviceTimeAtVerify: t,
          latestSeen: t.add(const Duration(days: 5)),
          now: t.add(const Duration(days: 5, minutes: -5)),
        ),
        isA<LicenceFull>(),
      );
    });

    test('clock set before the check time', () {
      expect(
        evaluateOfflineLicence(
          licence: licence(),
          deviceTimeAtVerify: t,
          latestSeen: null,
          now: t.subtract(const Duration(hours: 1)),
        ),
        const LicenceReadOnly(ReadOnlyReason.clockMovedBack),
      );
    });

    test('clock check applies even with the emergency switch off', () {
      expect(
        evaluateOfflineLicence(
          licence: licence(enforced: false),
          deviceTimeAtVerify: t,
          latestSeen: t.add(const Duration(days: 5)),
          now: t.add(const Duration(days: 1)),
        ),
        const LicenceReadOnly(ReadOnlyReason.clockMovedBack),
      );
    });
  });

  group('not verified', () {
    test('no licence', () {
      expect(
        at(Duration.zero, noLicence: true),
        const LicenceReadOnly(ReadOnlyReason.notVerified),
      );
    });

    test('no check time', () {
      expect(
        evaluateOfflineLicence(
          licence: licence(),
          deviceTimeAtVerify: null,
          latestSeen: null,
          now: t,
        ),
        const LicenceReadOnly(ReadOnlyReason.notVerified),
      );
    });
  });

  group('check time must match the signed licence', () {
    test('check time far from the signed time is treated as a wrong clock',
        () {
      // An old token paired with a fresh check time (edited storage), or a
      // device clock that was days off when the licence was received.
      expect(
        evaluateOfflineLicence(
          licence: licence(verifiedAt: t.subtract(const Duration(days: 20))),
          deviceTimeAtVerify: t,
          latestSeen: t,
          now: t.add(const Duration(hours: 1)),
        ),
        const LicenceReadOnly(ReadOnlyReason.clockMovedBack),
      );
    });

    test('a few hours of clock difference is accepted', () {
      expect(
        evaluateOfflineLicence(
          licence: licence(verifiedAt: t.subtract(const Duration(hours: 5))),
          deviceTimeAtVerify: t,
          latestSeen: t,
          now: t.add(const Duration(hours: 1)),
        ),
        isA<LicenceFull>(),
      );
    });
  });
}
