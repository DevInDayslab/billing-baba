import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/application/device_passcode_provider.dart';
import 'package:billing_baba/features/app_lock/data/app_passcode_crypto.dart';
import 'package:billing_baba/features/app_lock/presentation/app_lock_verify_dialog.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/general_settings_passcode_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Enable / disable / change the passcode from settings. All of it applies to
/// this device only.
abstract final class AppLockSettingsActions {
  static Future<void> setAppLock(
    BuildContext context,
    WidgetRef ref,
    bool enabled,
  ) async {
    final passcode = ref.read(devicePasscodeProvider.notifier);
    final lock = ref.read(appLockProvider.notifier);
    if (enabled) {
      if (!await _ensurePin(context, passcode)) return;
      // Whoever just set the PIN should not be locked out immediately.
      lock.markUnlocked();
      await passcode.setAppLock(true);
      return;
    }
    if (!await _confirmTurnOff(context, 'turn off app lock')) return;
    await passcode.setAppLock(false);
  }

  static Future<void> setEditDelete(
    BuildContext context,
    WidgetRef ref,
    bool enabled,
  ) async {
    final passcode = ref.read(devicePasscodeProvider.notifier);
    if (enabled) {
      if (!await _ensurePin(context, passcode)) return;
      await passcode.setEditDelete(true);
      return;
    }
    if (!await _confirmTurnOff(context, 'stop asking on edit/delete')) return;
    await passcode.setEditDelete(false);
  }

  static Future<void> changePasscode(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final passcode = ref.read(devicePasscodeProvider.notifier);
    final check = await showAppLockVerifyDialog(
      context,
      title: 'Current passcode',
      subtitle: 'Enter your current passcode.',
    );
    if (!context.mounted) return;
    switch (check) {
      case PasscodeCheckResult.cancelled:
      case PasscodeCheckResult.turnedOff:
        return;
      case PasscodeCheckResult.changed:
        break;
      case PasscodeCheckResult.verified:
        final next = await showGeneralPasscodeSetupDialog(context);
        if (next == null || !AppPasscodeCrypto.isValidPin(next)) return;
        await passcode.savePin(next);
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Passcode updated')),
    );
  }

  /// Makes sure the person knows this device's PIN, creating one if needed.
  static Future<bool> _ensurePin(
    BuildContext context,
    DevicePasscodeNotifier passcode,
  ) async {
    if (await passcode.hasPin()) {
      if (!context.mounted) return false;
      final check = await showAppLockVerifyDialog(
        context,
        subtitle: 'Confirm your passcode to turn this on.',
      );
      return check == PasscodeCheckResult.verified ||
          check == PasscodeCheckResult.changed;
    }
    if (!context.mounted) return false;
    final pin = await showGeneralPasscodeSetupDialog(context);
    if (pin == null || !AppPasscodeCrypto.isValidPin(pin)) return false;
    await passcode.savePin(pin);
    return true;
  }

  /// `true` when the caller still has to switch the protection off.
  static Future<bool> _confirmTurnOff(
    BuildContext context,
    String purpose,
  ) async {
    final check = await showAppLockVerifyDialog(
      context,
      title: 'Enter current passcode',
      subtitle: 'Confirm your passcode to $purpose.',
    );
    // `turnedOff` already switched everything off.
    return check == PasscodeCheckResult.verified ||
        check == PasscodeCheckResult.changed;
  }
}
