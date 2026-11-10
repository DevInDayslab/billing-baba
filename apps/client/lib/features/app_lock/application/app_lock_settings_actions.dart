import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/data/app_passcode_crypto.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/general_settings_passcode_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Enable / disable / change passcode from General settings (local hash + synced flag).
abstract final class AppLockSettingsActions {
  static Future<bool> enablePasscode(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final pin = await showGeneralPasscodeSetupDialog(context);
    if (pin == null) return false;
    if (!AppPasscodeCrypto.isValidPin(pin)) return false;

    final repo = await ref.read(appLockRepositoryProvider.future);
    await repo.savePin(pin);
    await ref.read(generalSettingsProvider.notifier).patch(
      (s) => s.copyWith(enablePasscode: true, appPasscode: ''),
    );
    ref.read(appLockProvider.notifier).markUnlocked();
    return true;
  }

  static Future<bool> disablePasscode(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final pin = await showGeneralPasscodeVerifyDialog(
      context,
      title: 'Enter current passcode',
      message: 'Confirm your passcode to turn off app lock.',
    );
    if (pin == null) return false;

    final repo = await ref.read(appLockRepositoryProvider.future);
    final ok = await repo.verifyPin(pin);
    if (!ok) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Incorrect passcode')),
        );
      }
      return false;
    }

    await repo.clearPin();
    await ref.read(generalSettingsProvider.notifier).patch(
      (s) => s.copyWith(enablePasscode: false, appPasscode: ''),
    );
    await ref.read(appLockProvider.notifier).syncWithSettings();
    return true;
  }

  static Future<bool> changePasscode(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final current = await showGeneralPasscodeVerifyDialog(
      context,
      title: 'Current passcode',
      message: 'Enter your current passcode.',
    );
    if (current == null) return false;

    final repo = await ref.read(appLockRepositoryProvider.future);
    if (!await repo.verifyPin(current)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Incorrect passcode')),
        );
      }
      return false;
    }

    final next = await showGeneralPasscodeSetupDialog(context);
    if (next == null) return false;

    await repo.savePin(next);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Passcode updated')),
      );
    }
    return true;
  }

  static Future<bool> completeDeviceSetup(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final pin = await showGeneralPasscodeSetupDialog(context);
    if (pin == null) return false;
    await ref.read(appLockProvider.notifier).saveLocalPin(pin);
    return true;
  }

  static Future<bool> ensureDevicePasscode(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final repo = await ref.read(appLockRepositoryProvider.future);
    if (await repo.hasPinHash()) return true;
    if (!context.mounted) return false;
    final pin = await showGeneralPasscodeSetupDialog(context);
    if (pin == null || !context.mounted) return false;
    await repo.savePin(pin);
    return true;
  }

  static Future<void> savePin(WidgetRef ref, String pin) async {
    final repo = await ref.read(appLockRepositoryProvider.future);
    await repo.savePin(pin);
  }

  static Future<void> clearPin(WidgetRef ref) async {
    final repo = await ref.read(appLockRepositoryProvider.future);
    await repo.clearPin();
  }
}
