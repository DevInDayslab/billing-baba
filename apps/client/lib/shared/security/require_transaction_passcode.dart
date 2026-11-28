import 'package:billing_baba/features/app_lock/application/device_passcode_provider.dart';
import 'package:billing_baba/features/app_lock/presentation/app_lock_verify_dialog.dart';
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
/// When Settings → Transaction → More → passcode for edit/delete is off on
/// this device, returns `true` immediately.
Future<bool> requireTransactionPasscode(
  BuildContext context,
  WidgetRef ref,
) async {
  final settings = await ref.read(devicePasscodeProvider.future);
  if (!settings.editDelete) return true;
  if (!context.mounted) return false;

  final check = await showAppLockVerifyDialog(context);
  return check != PasscodeCheckResult.cancelled;
}

Future<void> withTransactionPasscode(
  BuildContext context,
  WidgetRef ref,
  Future<void> Function() run,
) async {
  if (!await requireTransactionPasscode(context, ref)) return;
  await run();
}
