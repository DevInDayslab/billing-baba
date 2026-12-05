import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';

/// How long a plan the server last confirmed keeps working without the
/// server being reachable.
///
/// Online, the server's answer always wins; this only decides what the saved
/// plan is worth while offline.
abstract final class OfflineLicensePolicy {
  /// After this long without the server confirming the plan, editing stops
  /// until the app goes online once. Covers plans refunded or cancelled while
  /// a device stays offline.
  static const maxOffline = Duration(days: 30);

  /// A plan that expires while offline keeps working this long.
  static const graceAfterExpiry = Duration(days: 3);

  /// Warn this long before [maxOffline] runs out.
  static const warnBefore = Duration(days: 7);

  static OfflineLicenseState evaluate({
    required AccountEntitlements cached,
    required DateTime? verifiedAt,
    required DateTime now,
  }) {
    if (!cached.licensed) return const OfflineLicenseState.unlicensed();

    // Saved before verification times were recorded: honour it until the
    // plan's own expiry; the next online check records the time.
    final checkBy = verifiedAt?.add(maxOffline);
    if (checkBy != null && !now.isBefore(checkBy)) {
      return const OfflineLicenseState(
        status: OfflineLicenseStatus.needsCheck,
      );
    }

    final expiry = DateTime.tryParse(cached.expiresAt ?? '');
    if (expiry != null && !now.isBefore(expiry)) {
      final graceEnds = expiry.add(graceAfterExpiry);
      if (!now.isBefore(graceEnds)) {
        return const OfflineLicenseState(status: OfflineLicenseStatus.expired);
      }
      return OfflineLicenseState(
        status: OfflineLicenseStatus.inGrace,
        until: _earlier(graceEnds, checkBy),
      );
    }

    return OfflineLicenseState(
      status: OfflineLicenseStatus.active,
      until: checkBy,
      warn: checkBy != null && !now.isBefore(checkBy.subtract(warnBefore)),
    );
  }

  static DateTime _earlier(DateTime a, DateTime? b) =>
      b != null && b.isBefore(a) ? b : a;
}

enum OfflineLicenseStatus {
  /// Works offline as normal.
  active,

  /// Plan expired while offline; inside the grace period.
  inGrace,

  /// Too long since the server confirmed the plan.
  needsCheck,

  /// Plan expired and the grace period is over.
  expired,

  /// No plan was saved.
  unlicensed,
}

class OfflineLicenseState {
  const OfflineLicenseState({
    required this.status,
    this.until,
    this.warn = false,
  });

  const OfflineLicenseState.unlicensed()
    : status = OfflineLicenseStatus.unlicensed,
      until = null,
      warn = false;

  final OfflineLicenseStatus status;

  /// When editing stops unless the app goes online.
  final DateTime? until;

  /// Close enough to [until] to tell the owner.
  final bool warn;

  bool get canEdit =>
      status == OfflineLicenseStatus.active ||
      status == OfflineLicenseStatus.inGrace;
}
