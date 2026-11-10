import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/general_settings_passcode_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Ensures a device PIN exists; opens setup dialog when missing.
abstract final class AppLockSettingsActions {
  static Future<bool> ensureDevicePasscode(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final repo = await ref.read(appLockRepositoryProvider.future);
    if (await repo.hasPin()) return true;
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
