import 'dart:async';

import 'package:billing_baba/features/auth/application/account_deleted_notice_provider.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tells the user, once, that they were signed out because their account's
/// scheduled deletion has run and that its data is gone from this device.
///
/// Wraps the login screen, which is where the app lands after that sign-out.
class AccountDeletedNoticeListener extends ConsumerStatefulWidget {
  const AccountDeletedNoticeListener({required this.child, super.key});

  final Widget child;

  static const title = 'Your account was deleted';
  static const message =
      'This account was deleted as requested, so you have been signed out. '
      'Its '
      'businesses, customers, items, invoices and other records have also '
      'been removed from this device.';
  static const followUp =
      'You can sign in again with your mobile number to start a new, empty '
      'account.';

  @override
  ConsumerState<AccountDeletedNoticeListener> createState() =>
      _AccountDeletedNoticeListenerState();
}

class _AccountDeletedNoticeListenerState
    extends ConsumerState<AccountDeletedNoticeListener> {
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(accountDeletedNoticeProvider)) {
        unawaited(_show());
      }
    });
  }

  Future<void> _show() async {
    if (_showing) return;
    _showing = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.person_off_outlined, size: 32),
        title: const Text(AccountDeletedNoticeListener.title),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AccountDeletedNoticeListener.message),
            SizedBox(height: 12),
            Text(AccountDeletedNoticeListener.followUp),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    _showing = false;
    await ref.read(authProvider.notifier).acknowledgeAccountDeletedNotice();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(accountDeletedNoticeProvider, (previous, next) {
      if (next && previous != true) {
        unawaited(_show());
      }
    });
    return widget.child;
  }
}
