import 'package:billing_baba/core/providers/business_scope_invalidation.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/application/device_passcode_provider.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:billing_baba/features/app_lock/presentation/app_lock_verify_dialog.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum CompanyPasscodeResult {
  /// This device has no app lock for the company, or it is open and unlocked.
  notRequired,

  /// The correct passcode was entered.
  verified,

  denied,
}

/// Asks for [businessId]'s passcode when this device locks that company.
Future<CompanyPasscodeResult> confirmCompanyPasscode(
  BuildContext context, {
  required String businessId,
  String? companyName,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final lock = container.read(appLockProvider);
  if (sessionBusinessId(container.read(authProvider)) == businessId &&
      lock.businessId == businessId &&
      !lock.isGating) {
    return CompanyPasscodeResult.notRequired;
  }

  final repository = await container.read(appLockRepositoryFactoryProvider)(
    businessId,
  );
  final legacy = container.read(legacyPasscodeSettingsProvider);
  final settings = await repository.loadSettings(
    legacy: () => legacy(businessId),
  );
  if (!settings.appLock) return CompanyPasscodeResult.notRequired;
  if (!context.mounted) return CompanyPasscodeResult.denied;

  final check = await showAppLockVerifyDialog(
    context,
    subtitle: 'Enter the passcode of ${companyName ?? 'this company'}.',
    repository: repository,
  );
  return check == PasscodeCheckResult.verified
      ? CompanyPasscodeResult.verified
      : CompanyPasscodeResult.denied;
}

/// Opens [businessId] after [confirmCompanyPasscode], so the lock screen does
/// not ask for the passcode that was just entered.
Future<void> openVerifiedCompany(
  ProviderContainer container, {
  required String businessId,
  required CompanyPasscodeResult passcode,
}) async {
  final lock = container.read(appLockProvider.notifier);
  final ticket = lock.beginTemporaryAccess(
    passcode == CompanyPasscodeResult.verified ? businessId : null,
  );
  try {
    await container.read(authProvider.notifier).selectBusiness(businessId);
  } finally {
    if (ticket != null) lock.endTemporaryAccess(ticket);
  }
}

/// Runs a company-list [action] that works on [businessId]'s data without
/// opening the company: asks for its passcode first and puts the session back
/// afterwards. Returns null when the action did not run.
Future<T?> runProtectedCompanyAction<T>(
  BuildContext context, {
  required String businessId,
  required Future<T> Function() action,
  String? companyName,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final passcode = await confirmCompanyPasscode(
    context,
    businessId: businessId,
    companyName: companyName,
  );
  if (passcode == CompanyPasscodeResult.denied) return null;

  final lock = container.read(appLockProvider.notifier);
  final authBefore = container.read(authProvider);
  final lockBefore = container.read(appLockProvider);
  final ticket = lock.beginTemporaryAccess(
    passcode == CompanyPasscodeResult.verified ? businessId : null,
  );
  if (ticket == null) {
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Please wait for the current company action to finish.'),
      ),
    );
    return null;
  }

  try {
    return await action();
  } finally {
    if (lock.endTemporaryAccess(ticket)) {
      await _restoreSession(
        container,
        authBefore: authBefore,
        lockBefore: lockBefore,
        usedBusinessId: businessId,
      );
    }
  }
}

Future<void> _restoreSession(
  ProviderContainer container, {
  required AuthState authBefore,
  required AppLockState lockBefore,
  required String usedBusinessId,
}) async {
  bool isStillOnUsedCompany() =>
      sessionBusinessId(container.read(authProvider)) == usedBusinessId;
  if (!isStillOnUsedCompany()) return;

  final auth = container.read(authProvider.notifier);
  final lock = container.read(appLockProvider.notifier);
  final previousId = sessionBusinessId(authBefore);

  if (authBefore.status == AuthStatus.needsBusinessSelection) {
    await auth.enterBusinessSelection();
  } else if (previousId != null && previousId != usedBusinessId) {
    // Going back to a company that was already unlocked must not ask again.
    final ticket = lock.beginTemporaryAccess(
      lockBefore.status == AppLockStatus.unlocked ? previousId : null,
    );
    try {
      await auth.selectBusiness(previousId);
      invalidateAllBusinessScopedProvidersOn(container);
    } on Object {
      // Handled below: the company still in the session gets locked.
    } finally {
      if (ticket != null) lock.endTemporaryAccess(ticket);
    }
  } else {
    return;
  }

  // Could not leave the company (for example offline): lock it.
  if (isStillOnUsedCompany()) lock.lock();
}
