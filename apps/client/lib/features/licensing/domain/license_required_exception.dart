import 'package:billing_baba/features/licensing/domain/offline_licence_policy.dart';

/// Thrown when a local or sync mutation is attempted without an active subscription.
///
/// When [offlineReason] is set, the account may well have a plan: writes are
/// blocked only because the licence could not be confirmed on this device
/// (offline too long, device clock moved back, ...). [message] then explains
/// that reason instead of claiming there is no subscription.
class LicenseRequiredException implements Exception {
  LicenseRequiredException({this.offlineReason})
    : message = offlineReason == null
          ? defaultMessage
          : readOnlyReasonMessage(offlineReason);

  static const defaultMessage =
      'An active subscription is required to save or change data.';

  final ReadOnlyReason? offlineReason;
  final String message;

  /// Whether [text] is one of the messages this exception can carry.
  static bool isLicenseMessage(String? text) {
    if (text == null) return false;
    if (text == defaultMessage) return true;
    return ReadOnlyReason.values.any((r) => readOnlyReasonMessage(r) == text);
  }

  /// The offline reason whose message is [text], if any.
  static ReadOnlyReason? offlineReasonForMessage(String? text) {
    for (final reason in ReadOnlyReason.values) {
      if (readOnlyReasonMessage(reason) == text) return reason;
    }
    return null;
  }

  @override
  String toString() => message;
}
