import 'package:billing_baba/features/licensing/domain/signed_licence.dart';
import 'package:flutter/foundation.dart';

/// Why the app is read-only when it cannot confirm the licence online.
enum ReadOnlyReason { offlineTooLong, planEnded, clockMovedBack, notVerified }

/// User-facing explanation for [reason]: shown in the banner and wherever a
/// blocked write reports its error.
String readOnlyReasonMessage(ReadOnlyReason reason) => switch (reason) {
  ReadOnlyReason.offlineTooLong || ReadOnlyReason.notVerified =>
    'Read-only: connect to the internet to confirm your plan. '
        'Your data is safe and you can still view everything.',
  ReadOnlyReason.planEnded =>
    'Your plan has ended. Connect to the internet to renew.',
  ReadOnlyReason.clockMovedBack =>
    'Your device date looks wrong. Connect to the internet to continue billing.',
};

/// What the device may do on the strength of its stored signed licence.
@immutable
sealed class OfflineLicenceState {
  const OfflineLicenceState();
}

class LicenceFull extends OfflineLicenceState {
  const LicenceFull();

  @override
  bool operator ==(Object other) => other is LicenceFull;

  @override
  int get hashCode => (LicenceFull).hashCode;
}

/// Offline long enough to warn ("connect soon"); everything still works.
class LicenceWarning extends OfflineLicenceState {
  const LicenceWarning({required this.daysOffline, required this.daysLeft});

  final int daysOffline;

  /// Whole days (rounded up) until the app becomes read-only.
  final int daysLeft;

  @override
  bool operator ==(Object other) =>
      other is LicenceWarning &&
      other.daysOffline == daysOffline &&
      other.daysLeft == daysLeft;

  @override
  int get hashCode => Object.hash(daysOffline, daysLeft);
}

class LicenceReadOnly extends OfflineLicenceState {
  const LicenceReadOnly(this.reason);

  final ReadOnlyReason reason;

  @override
  bool operator ==(Object other) =>
      other is LicenceReadOnly && other.reason == reason;

  @override
  int get hashCode => reason.hashCode;
}

/// Clock differences smaller than this are treated as normal drift.
const kClockTolerance = Duration(minutes: 10);

/// Largest accepted gap between the device clock when the licence was received
/// and the server's signed check time. A bigger gap means the stored check
/// time does not belong to this licence, or the device clock was far off.
const kMaxVerifySkew = Duration(hours: 24);

/// Applies the offline licence policy
/// (docs/superpowers/specs/2026-12-05-offline-licence-policy-design.md §4).
///
/// [deviceTimeAtVerify] is the device clock when [licence] was received online;
/// [latestSeen] is the latest device time the app has recorded.
OfflineLicenceState evaluateOfflineLicence({
  required SignedLicence? licence,
  required DateTime? deviceTimeAtVerify,
  required DateTime? latestSeen,
  required DateTime now,
}) {
  if (licence == null || deviceTimeAtVerify == null) {
    return const LicenceReadOnly(ReadOnlyReason.notVerified);
  }

  if (deviceTimeAtVerify.difference(licence.verifiedAt).abs() > kMaxVerifySkew) {
    return const LicenceReadOnly(ReadOnlyReason.clockMovedBack);
  }

  final earliestAllowed = [
    deviceTimeAtVerify,
    ?latestSeen,
  ].reduce((a, b) => a.isAfter(b) ? a : b).subtract(kClockTolerance);
  if (now.isBefore(earliestAllowed)) {
    return const LicenceReadOnly(ReadOnlyReason.clockMovedBack);
  }

  if (!licence.licensed) {
    return const LicenceReadOnly(ReadOnlyReason.planEnded);
  }
  final expiresAt = licence.expiresAt;
  if (expiresAt != null) {
    final serverNow = now.add(
      licence.verifiedAt.difference(deviceTimeAtVerify),
    );
    if (!serverNow.isBefore(expiresAt)) {
      return const LicenceReadOnly(ReadOnlyReason.planEnded);
    }
  }

  if (licence.enforced) {
    final elapsed = now.difference(deviceTimeAtVerify);
    final readOnlyAfter = Duration(
      days: licence.maxOfflineDays + licence.graceDays,
    );
    if (elapsed >= readOnlyAfter) {
      return const LicenceReadOnly(ReadOnlyReason.offlineTooLong);
    }
    if (elapsed >= Duration(days: licence.maxOfflineDays)) {
      final remaining = readOnlyAfter - elapsed;
      final daysLeft = (remaining.inMicroseconds / Duration.microsecondsPerDay)
          .ceil();
      return LicenceWarning(daysOffline: elapsed.inDays, daysLeft: daysLeft);
    }
  }

  return const LicenceFull();
}
