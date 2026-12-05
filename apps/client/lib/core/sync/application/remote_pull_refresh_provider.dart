import 'package:billing_baba/core/providers/data_refresh.dart';
import 'package:billing_baba/core/sync/application/remote_pull_ui_refresh.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reloads screens after another device's changes arrive.
///
/// Watched at the app root so it works on desktop and mobile alike, whether or
/// not a sync indicator is on screen.
final remotePullRefreshProvider = Provider<void>((ref) {
  final gate = RemotePullUiRefreshGate();
  ref
    ..onDispose(gate.dispose)
    ..listen(syncStateProvider, (previous, next) {
      next.whenData((state) {
        gate.handle(
          previousLifecycle: previous?.asData?.value.lifecycle,
          next: state,
          refresh: (changed) {
            if (ref.mounted) refreshAfterRemotePull(ref, changed);
          },
        );
      });
    });
});
