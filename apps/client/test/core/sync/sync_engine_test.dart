import 'dart:async';

import 'package:billing_baba/core/sync/engine/connectivity_monitor.dart';
import 'package:billing_baba/core/sync/engine/sync_coordinator.dart';
import 'package:billing_baba/core/sync/engine/sync_engine.dart';
import 'package:billing_baba/core/sync/engine/sync_scheduler.dart';
import 'package:billing_baba/core/sync/models/sync_result.dart';
import 'package:billing_baba/core/sync/models/sync_state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeConnectivity implements ConnectivityMonitor {
  final _changes = StreamController<SyncConnectivityStatus>.broadcast();

  @override
  SyncConnectivityStatus status = SyncConnectivityStatus.online;

  void go(SyncConnectivityStatus next) {
    status = next;
    _changes.add(next);
  }

  @override
  Stream<SyncConnectivityStatus> get onStatusChanged => _changes.stream;

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<SyncConnectivityStatus> checkNow() async => status;

  @override
  Future<void> dispose() async => _changes.close();
}

class _FakeCoordinator implements SyncCoordinator {
  int passes = 0;
  bool succeed = true;
  Completer<void>? hold;

  @override
  Future<SyncResult> orchestrate({
    required SyncState currentState,
    required SyncStateEmitter emit,
  }) async {
    passes += 1;
    await hold?.future;
    return SyncResult(success: succeed, completedAt: DateTime.now().toUtc());
  }

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The engine logs, and logging reads the environment.
  setUpAll(() => dotenv.loadFromString(envString: 'APP_ENV=test'));

  late _FakeConnectivity connectivity;
  late _FakeCoordinator coordinator;
  late StreamController<Set<String>> localChanges;
  late SyncEngine engine;

  setUp(() {
    connectivity = _FakeConnectivity();
    coordinator = _FakeCoordinator();
    localChanges = StreamController<Set<String>>.broadcast();
    engine = SyncEngine(
      connectivityMonitor: connectivity,
      scheduler: SyncScheduler(periodicInterval: const Duration(hours: 1)),
      coordinator: coordinator,
      localChanges: () => localChanges.stream,
      localChangeDebounce: const Duration(milliseconds: 20),
    );
    addTearDown(() async {
      await engine.dispose();
      await localChanges.close();
    });
  });

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 80));

  Future<void> startAndSettle() async {
    await engine.start();
    await settle();
    coordinator.passes = 0;
  }

  test('a request during a pass runs one more pass afterwards', () async {
    await startAndSettle();
    coordinator.hold = Completer<void>();

    final first = engine.syncNow();
    await settle();
    final second = engine.syncNow();
    final third = engine.syncNow();
    expect(coordinator.passes, 1);

    coordinator.hold!.complete();
    coordinator.hold = null;
    await Future.wait([first, second, third]);

    expect(coordinator.passes, 2);
  });

  test('a failing pass does not loop', () async {
    await startAndSettle();
    coordinator
      ..hold = Completer<void>()
      ..succeed = false;
    final first = engine.syncNow();
    await settle();
    unawaited(engine.syncNow());
    coordinator.hold!.complete();

    expect((await first).success, isFalse);
    expect(coordinator.passes, 1);
  });

  test('saving locally uploads shortly after, once per burst', () async {
    await startAndSettle();

    localChanges
      ..add({'a'})
      ..add({'a', 'b'})
      ..add({'a', 'b', 'c'});
    await settle();
    expect(coordinator.passes, 1);

    // Jobs finishing is not a new change.
    localChanges
      ..add({'c'})
      ..add({});
    await settle();
    expect(coordinator.passes, 1);
  });

  test('local changes wait while offline, then sync on reconnect', () async {
    await startAndSettle();
    connectivity.go(SyncConnectivityStatus.offline);
    await settle();

    localChanges.add({'a'});
    await settle();
    expect(coordinator.passes, 0);

    connectivity.go(SyncConnectivityStatus.online);
    await settle();
    expect(coordinator.passes, 1);
  });

  test('returning to the app syncs at once', () async {
    await startAndSettle();
    final binding = TestWidgetsFlutterBinding.instance
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle();

    expect(coordinator.passes, 1);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
}
