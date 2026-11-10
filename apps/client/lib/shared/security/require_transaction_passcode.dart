import 'package:billing_baba/features/app_lock/application/app_lock_settings_actions.dart';
import 'package:billing_baba/features/app_lock/presentation/app_lock_verify_dialog.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether this menu action changes or removes a saved transaction.
bool transactionActionNeedsPasscode(String action) {
  return switch (action) {
    'view_edit' ||
    'edit' ||
    'delete' ||
    'cancel' ||
    'cancel_transaction' ||
    'finalize' => true,
    String a when a.startsWith('convert_') => true,
    _ => false,
  };
}

/// Returns `true` when edit/delete (or similar) may proceed.
///
/// When Settings → Transaction → More → passcode for edit/delete is off,
/// returns `true` immediately.
Future<bool> requireTransactionPasscode(
  BuildContext context,
  WidgetRef ref,
) async {
  final enabled = ref.read(passcodeForEditDeleteEnabledProvider);
  if (!enabled) return true;

  if (!context.mounted) return false;
  final configured = await AppLockSettingsActions.ensureDevicePasscode(
    context,
    ref,
  );
  if (!configured || !context.mounted) return false;

  return showAppLockVerifyDialog(context, ref);
}

Future<void> withTransactionPasscode(
  BuildContext context,
  WidgetRef ref,
  Future<void> Function() run,
) async {
  if (!await requireTransactionPasscode(context, ref)) return;
  await run();
}
