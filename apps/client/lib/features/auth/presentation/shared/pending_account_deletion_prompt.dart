import 'dart:async';

import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/application/pending_account_deletion_provider.dart';
import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/presentation/shared/delete_account_flow.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// An account scheduled for deletion cannot be used: requesting deletion
/// signs it out everywhere. Signing in again asks whether to cancel the
/// deletion and continue, or keep it and stay signed out.
///
/// Also tells a device that was signed out because of such a request why.
/// Wraps the login screen, which is where both cases land.
class PendingAccountDeletionListener extends ConsumerStatefulWidget {
  const PendingAccountDeletionListener({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<PendingAccountDeletionListener> createState() =>
      _PendingAccountDeletionListenerState();
}

class _PendingAccountDeletionListenerState
    extends ConsumerState<PendingAccountDeletionListener> {
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final pending = ref.read(pendingAccountDeletionProvider);
      if (pending != null) {
        unawaited(_askToCancel(pending));
        return;
      }
      final signedOut = await ref
          .read(authProvider.notifier)
          .takeAccountDeletionPendingNotice();
      if (signedOut && mounted) unawaited(_showSignedOutNotice());
    });
  }

  Future<void> _askToCancel(AuthSession session) async {
    if (_showing) return;
    _showing = true;
    final at = session.accountDeletionScheduledAt;
    final continueSignIn = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, size: 32),
        title: const Text('Your account is scheduled for deletion'),
        content: Text(
          '${at != null ? 'It will be permanently deleted on '
                    '${DeleteAccountFlow.formatDate(at)}.' : 'It will be permanently deleted soon.'}\n\n'
          'If you sign in now, the deletion will be cancelled and your '
          'account and data will be kept.\n\n'
          'To let the deletion go ahead, stay signed out.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Keep deletion'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cancel deletion & sign in'),
          ),
        ],
      ),
    );
    _showing = false;
    if (!mounted) return;

    final notifier = ref.read(authProvider.notifier);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (continueSignIn != true) {
      await notifier.keepAccountDeletion();
      messenger?.showSnackBar(
        const SnackBar(
          content: Text(
            'You are signed out. Your account will be deleted as scheduled.',
          ),
        ),
      );
      return;
    }

    try {
      await notifier.cancelAccountDeletionAndContinue();
      messenger?.showSnackBar(
        const SnackBar(
          content: Text(
            'Account deletion cancelled. Your account and data are safe.',
          ),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(_errorMessage(error)),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () {
              final held = ref.read(pendingAccountDeletionProvider);
              if (mounted && held != null) unawaited(_askToCancel(held));
            },
          ),
        ),
      );
    }
  }

  static String _errorMessage(Object error) {
    if (error is DioException && ApiErrorParser.isOffline(error)) {
      return "You're offline. The deletion was not cancelled. Connect to "
          'the internet and try again.';
    }
    return 'The deletion could not be cancelled. Please try again.';
  }

  Future<void> _showSignedOutNotice() async {
    if (_showing) return;
    _showing = true;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.logout, size: 32),
        title: const Text('Signed out'),
        content: const Text(
          'This account is scheduled for deletion, so it was signed out on '
          'this device.\n\n'
          'Signing in again before the deletion date will cancel the '
          'deletion.',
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
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthSession?>(pendingAccountDeletionProvider, (previous, next) {
      if (next != null && previous == null) {
        unawaited(_askToCancel(next));
      }
    });
    return widget.child;
  }
}
