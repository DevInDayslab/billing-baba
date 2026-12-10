import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/account_deletion_provider.dart';
import 'package:billing_baba/features/auth/presentation/shared/delete_account_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shown at the top of the app while the account is scheduled for deletion,
/// with a way to cancel. Nothing is shown otherwise.
class AccountDeletionBanner extends ConsumerWidget {
  const AccountDeletionBanner({super.key});

  /// Whether the banner currently has something to show.
  static bool isVisible(WidgetRef ref) =>
      ref.watch(accountDeletionProvider).value?.isScheduled ?? false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheduledAt = ref.watch(accountDeletionProvider).value?.scheduledAt;
    if (scheduledAt == null) return const SizedBox.shrink();

    const foreground = Color(0xFFB71C1C);
    return Material(
      color: const Color(0xFFFDECEA),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: foreground,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'Your account will be permanently deleted on '
                '${DeleteAccountFlow.formatDate(scheduledAt)}.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            TextButton(
              onPressed: () => DeleteAccountFlow.cancel(context, ref),
              style: TextButton.styleFrom(foregroundColor: foreground),
              child: const Text('Cancel deletion'),
            ),
          ],
        ),
      ),
    );
  }
}
