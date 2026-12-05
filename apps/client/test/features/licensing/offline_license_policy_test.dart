import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/licensing/domain/offline_license_policy.dart';
import 'package:billing_baba/features/licensing/presentation/offline_license_notice.dart';
import 'package:flutter_test/flutter_test.dart';

AccountEntitlements _plan({DateTime? expiresAt, bool licensed = true}) =>
    AccountEntitlements(
      licensed: licensed,
      plan: 'pro',
      planName: 'Pro',
      status: 'active',
      expiresAt: expiresAt?.toUtc().toIso8601String(),
      gstCompanyLimit: 2,
      gstCompanyCount: 0,
      maxGstCompaniesReached: false,
    );

void main() {
  final now = DateTime.utc(2026, 12, 5, 12);
  final farExpiry = DateTime.utc(2027, 12, 5);

  OfflineLicenseState eval(
    AccountEntitlements plan, {
    required Duration sinceCheck,
  }) => OfflineLicensePolicy.evaluate(
    cached: plan,
    verifiedAt: now.subtract(sinceCheck),
    now: now,
  );

  test('works offline for 30 days after the last check', () {
    final s = eval(
      _plan(expiresAt: farExpiry),
      sinceCheck: const Duration(days: 3),
    );
    expect(s.status, OfflineLicenseStatus.active);
    expect(s.canEdit, isTrue);
    expect(s.warn, isFalse);
    expect(s.until, now.add(const Duration(days: 27)));
  });

  test('warns in the last 7 days', () {
    final s = eval(
      _plan(expiresAt: farExpiry),
      sinceCheck: const Duration(days: 24),
    );
    expect(s.canEdit, isTrue);
    expect(s.warn, isTrue);
    expect(offlineLicenseMessage(s), contains('Connect to the internet by'));
  });

  test('stops editing after 30 days without a check', () {
    final s = eval(
      _plan(expiresAt: farExpiry),
      sinceCheck: const Duration(days: 30),
    );
    expect(s.status, OfflineLicenseStatus.needsCheck);
    expect(s.canEdit, isFalse);
  });

  test('plan that expired while offline gets 3 days of grace', () {
    final s = eval(
      _plan(expiresAt: now.subtract(const Duration(days: 1))),
      sinceCheck: const Duration(days: 10),
    );
    expect(s.status, OfflineLicenseStatus.inGrace);
    expect(s.canEdit, isTrue);
    expect(s.until, now.add(const Duration(days: 2)));
  });

  test('grace ends 3 days after expiry', () {
    final s = eval(
      _plan(expiresAt: now.subtract(const Duration(days: 3))),
      sinceCheck: const Duration(days: 10),
    );
    expect(s.status, OfflineLicenseStatus.expired);
    expect(s.canEdit, isFalse);
  });

  test('grace never extends past the 30-day check limit', () {
    final s = eval(
      _plan(expiresAt: now.subtract(const Duration(hours: 1))),
      sinceCheck: const Duration(days: 29),
    );
    expect(s.status, OfflineLicenseStatus.inGrace);
    expect(s.until, now.add(const Duration(days: 1)));
  });

  test('saved before check times were recorded: honoured until expiry', () {
    final s = OfflineLicensePolicy.evaluate(
      cached: _plan(expiresAt: farExpiry),
      verifiedAt: null,
      now: now,
    );
    expect(s.canEdit, isTrue);
    expect(offlineLicenseMessage(s), isNull);
  });

  test('no plan saved', () {
    final s = eval(_plan(licensed: false), sinceCheck: Duration.zero);
    expect(s.status, OfflineLicenseStatus.unlicensed);
    expect(s.canEdit, isFalse);
    expect(offlineLicenseMessage(s), isNull);
  });
}
