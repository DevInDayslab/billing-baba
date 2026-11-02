import 'package:billing_baba/core/sync/application/remote_pull_ui_refresh.dart';
import 'package:billing_baba/core/sync/engine/sync_scheduler.dart';
import 'package:billing_baba/core/sync/models/sync_state.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _idleWithPull = SyncState(
  lastDownloadedCount: 2,
);

void main() {
  group('shouldRefreshAfterRemotePull', () {
    test('is true when syncing becomes idle with downloaded rows', () {
      expect(
        shouldRefreshAfterRemotePull(
          previousLifecycle: SyncLifecycleState.syncing,
          next: const SyncState(lastDownloadedCount: 3),
        ),
        isTrue,
      );
    });

    test('is false when pull count is zero', () {
      expect(
        shouldRefreshAfterRemotePull(
          previousLifecycle: SyncLifecycleState.syncing,
          next: SyncState.initial,
        ),
        isFalse,
      );
    });

    test('is false when previous lifecycle was not syncing', () {
      expect(
        shouldRefreshAfterRemotePull(
          previousLifecycle: SyncLifecycleState.idle,
          next: const SyncState(lastDownloadedCount: 4),
        ),
        isFalse,
      );
    });
  });

  group('RemotePullUiRefreshGate', () {
    testWidgets('debounces refresh until the delay elapses', (tester) async {
      var calls = 0;
      final gate = RemotePullUiRefreshGate();
      addTearDown(gate.dispose);

      gate.handle(
        previousLifecycle: SyncLifecycleState.syncing,
        next: _idleWithPull,
        refresh: () => calls++,
      );

      expect(calls, 0);
      await tester.pump(const Duration(milliseconds: 999));
      expect(calls, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(calls, 1);
    });

    testWidgets('does not refresh when pull is zero', (tester) async {
      var calls = 0;
      final gate = RemotePullUiRefreshGate();
      addTearDown(gate.dispose);

      gate.handle(
        previousLifecycle: SyncLifecycleState.syncing,
        next: SyncState.initial,
        refresh: () => calls++,
      );

      await tester.pump(remotePullUiRefreshDebounce);
      expect(calls, 0);
    });

    testWidgets('coalesces two pull-complete events into one refresh', (
      tester,
    ) async {
      var calls = 0;
      final gate = RemotePullUiRefreshGate();
      addTearDown(gate.dispose);

      gate.handle(
        previousLifecycle: SyncLifecycleState.syncing,
        next: _idleWithPull,
        refresh: () => calls++,
      );
      gate.handle(
        previousLifecycle: SyncLifecycleState.syncing,
        next: _idleWithPull,
        refresh: () => calls++,
      );

      await tester.pump(remotePullUiRefreshDebounce);
      expect(calls, 1);
    });
  });

  group('SyncScheduler interval', () {
    test('keeps five minutes as the unnamed default', () {
      final scheduler = SyncScheduler();
      expect(scheduler.periodicInterval, kDefaultSyncInterval);
      expect(kDefaultSyncInterval, const Duration(minutes: 5));
    });

    test('live foreground interval is 30 seconds', () {
      expect(kForegroundSyncInterval, const Duration(seconds: 60));
      final scheduler = SyncScheduler(
        periodicInterval: kForegroundSyncInterval,
      );
      expect(scheduler.periodicInterval, const Duration(seconds: 30));
    });

    test('live syncSchedulerProvider uses the 30 second interval', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(syncSchedulerProvider).periodicInterval,
        kForegroundSyncInterval,
      );
    });
  });
}
