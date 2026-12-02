import 'package:billing_baba/features/licensing/domain/license_required_exception.dart';
import 'package:billing_baba/features/licensing/domain/offline_licence_policy.dart';

/// Process-wide gate synced from `AccountEntitlementsNotifier`.
///
/// Defaults to unlicensed until entitlements are applied so cold start cannot
/// mutate data before `/auth/me` returns. Local and read API paths stay open.
class LicenseMutationGate {
  LicenseMutationGate._();

  static final LicenseMutationGate instance = LicenseMutationGate._();

  bool _licensed = false;
  ReadOnlyReason? _offlineReadOnlyReason;

  bool get isLicensed => _licensed;

  /// Set when writes are blocked because the licence could not be confirmed
  /// online (offline too long, plan ended, clock, not verified). Null when
  /// writes are blocked because the server says there is no plan (preview).
  ReadOnlyReason? get offlineReadOnlyReason => _offlineReadOnlyReason;

  // Existing call sites use setLicensed(bool); kept as a method.
  // ignore: avoid_positional_boolean_parameters, use_setters_to_change_properties
  void setLicensed(bool licensed) {
    _licensed = licensed;
  }

  // Method form matches setLicensed at call sites.
  // ignore: use_setters_to_change_properties
  void setOfflineReadOnly(ReadOnlyReason? reason) {
    _offlineReadOnlyReason = reason;
  }

  void assertCanMutate() {
    if (!_licensed) {
      throw LicenseRequiredException(offlineReason: _offlineReadOnlyReason);
    }
  }
}

void assertLicensedMutation() => LicenseMutationGate.instance.assertCanMutate();
