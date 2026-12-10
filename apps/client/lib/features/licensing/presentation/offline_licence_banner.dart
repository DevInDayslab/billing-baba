import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/presentation/shared/account_deletion_banner.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/offline_licence_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String offlineWarningMessage(LicenceWarning warning) {
  final days = warning.daysLeft == 1 ? '1 day' : '${warning.daysLeft} days';
  return "You've been offline for ${warning.daysOffline} days. "
      'Connect to the internet within $days to keep billing.';
}

String offlineReadOnlyMessage(ReadOnlyReason reason) =>
    readOnlyReasonMessage(reason);

/// Shown at the top of the app shell while the licence could not be confirmed
/// online: a warning on offline days 15–17, then the read-only reason.
class OfflineLicenceBanner extends ConsumerWidget {
  const OfflineLicenceBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(offlineLicenceStateProvider);
    final (
      String message,
      Color background,
      Color foreground,
    ) = switch (state) {
      LicenceFull() => ('', Colors.transparent, Colors.transparent),
      LicenceWarning() => (
        offlineWarningMessage(state),
        const Color(0xFFFFF3E0),
        const Color(0xFFE65100),
      ),
      LicenceReadOnly(:final reason) => (
        offlineReadOnlyMessage(reason),
        const Color(0xFFFDECEA),
        const Color(0xFFB71C1C),
      ),
    };
    if (message.isEmpty) return const SizedBox.shrink();

    return Material(
      color: background,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Icon(Icons.wifi_off_rounded, size: 18, color: foreground),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mobile: puts [OfflineLicenceBanner] above [child] only while it has
/// something to say. The banner then takes the status-bar inset and the page
/// below no longer pads for it, so there is no blank strip either way.
class MobileLicenceBannerLayout extends ConsumerWidget {
  const MobileLicenceBannerLayout({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final licenceBanner =
        ref.watch(offlineLicenceStateProvider) is! LicenceFull;
    final deletionBanner = AccountDeletionBanner.isVisible(ref);
    if (!licenceBanner && !deletionBanner) return child;
    return Column(
      children: [
        SafeArea(
          bottom: false,
          child: Column(
            children: [
              if (licenceBanner) const OfflineLicenceBanner(),
              if (deletionBanner) const AccountDeletionBanner(),
            ],
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: child,
          ),
        ),
      ],
    );
  }
}

/// Explains why a write was blocked while offline read-only, with a Retry that
/// re-checks the licence.
Future<void> showOfflineReadOnlyDialog(
  BuildContext context,
  ReadOnlyReason reason, {
  required Future<void> Function() onRetry,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text("Can't save right now"),
      content: Text(offlineReadOnlyMessage(reason)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(dialogContext).pop();
            unawaited(onRetry());
          },
          child: const Text('Retry'),
        ),
      ],
    ),
  );
}
