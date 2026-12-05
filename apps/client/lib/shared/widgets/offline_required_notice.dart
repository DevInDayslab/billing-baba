import 'package:billing_baba/core/providers/connectivity_provider.dart';
import 'package:billing_baba/core/services/connectivity_service.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Wraps a screen that only works online (Drive, plans and checkout, Refer &
/// Earn, WhatsApp linking). Offline it shows a clear message with Retry
/// instead of failing requests.
class OfflineRequiredNotice extends ConsumerWidget {
  const OfflineRequiredNotice({
    required this.feature,
    required this.child,
    super.key,
  });

  /// Name used in the message, e.g. "Drive".
  final String feature;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connected = ref.watch(networkConnectivityProvider);
    if (connected) return child;

    return Material(
      type: MaterialType.transparency,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off_rounded, size: 40),
              const SizedBox(height: AppSpacing.md),
              Text(
                "You're offline. $feature needs an internet connection.",
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                onPressed: () async {
                  final online = await ConnectivityService().isConnected;
                  if (online) ref.invalidate(networkConnectivityProvider);
                },
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
