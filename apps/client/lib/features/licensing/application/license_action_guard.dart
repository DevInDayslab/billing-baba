import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/presentation/upgrade_plan_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class LicenseActionGuard {
  LicenseActionGuard(this._ref);

  final WidgetRef _ref;

  bool get isLicensed =>
      _ref.read(accountEntitlementsProvider)?.licensed ?? false;

  Future<bool> ensureLicensed(BuildContext context) async {
    if (isLicensed) {
      return true;
    }
    await showUpgradePlanSheet(context, _ref);
    final refreshed = await _ref
        .read(accountEntitlementsProvider.notifier)
        .refresh();
    return refreshed.licensed;
  }
}

final licenseActionGuardProvider = Provider<LicenseActionGuard>((ref) {
  throw UnimplementedError('Use LicenseActionGuard(ref) in widgets');
});
