import 'package:billing_baba/features/licensing/domain/license_required_exception.dart';

/// Process-wide gate synced from [AccountEntitlementsNotifier].
///
/// Defaults to unlicensed until entitlements are applied so cold start cannot
/// mutate data before `/auth/me` returns. Local and read API paths stay open.
class LicenseMutationGate {
  LicenseMutationGate._();

  static final LicenseMutationGate instance = LicenseMutationGate._();

  bool _licensed = false;

  bool get isLicensed => _licensed;

  void setLicensed(bool licensed) {
    _licensed = licensed;
  }

  void assertCanMutate() {
    if (!_licensed) {
      throw LicenseRequiredException();
    }
  }
}

void assertLicensedMutation() => LicenseMutationGate.instance.assertCanMutate();
