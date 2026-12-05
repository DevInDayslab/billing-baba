import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:billing_baba/features/app_lock/presentation/app_lock_lifecycle.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Starts unlocked, without the settings and storage behind the real one.
class _UnlockedController extends AppLockController {
  @override
  AppLockState build() =>
      const AppLockState(status: AppLockStatus.unlocked, businessId: 'biz-1');
}

class _Clock {
  DateTime time = DateTime(2026, 1, 1, 10);

  DateTime now() => time;
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  _Clock clock, {
  OperatingSystem os = OperatingSystem.android,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appLockProvider.overrideWith(_UnlockedController.new)],
      child: AppLockLifecycle(
        now: clock.now,
        platform: AppPlatform(os: os),
        child: const MaterialApp(home: Scaffold(body: Text('home'))),
      ),
    ),
  );
  return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
}

/// Lets [time] pass while the app keeps running.
Future<void> _wait(WidgetTester tester, _Clock clock, Duration time) async {
  const step = Duration(seconds: 15);
  for (var passed = Duration.zero; passed < time; passed += step) {
    clock.time = clock.time.add(step);
    await tester.pump(step);
  }
}

AppLockStatus _status(ProviderContainer container) =>
    container.read(appLockProvider).status;

void _send(WidgetTester tester, List<AppLifecycleState> states) {
  states.forEach(tester.binding.handleAppLifecycleStateChanged);
}

const _away = [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];

const _back = [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

void main() {
  for (final os in OperatingSystem.values) {
    testWidgets('${os.name}: leaving the app briefly does not lock', (
      tester,
    ) async {
      final clock = _Clock();
      final container = await _pump(tester, clock, os: os);

      _send(tester, _away);
      await _wait(tester, clock, const Duration(minutes: 10));
      _send(tester, _back);
      await tester.pump();

      expect(_status(container), AppLockStatus.unlocked);
    });
  }

  testWidgets('locks after 30 minutes without input', (tester) async {
    final clock = _Clock();
    final container = await _pump(tester, clock);

    await _wait(tester, clock, const Duration(minutes: 29));
    expect(_status(container), AppLockStatus.unlocked);

    await _wait(tester, clock, const Duration(minutes: 1));
    expect(_status(container), AppLockStatus.locked);
  });

  testWidgets('touches, mouse movement and keys keep it open', (tester) async {
    final clock = _Clock();
    final container = await _pump(tester, clock);
    const almost = Duration(minutes: 20);

    await _wait(tester, clock, almost);
    await tester.tap(find.text('home'));
    await _wait(tester, clock, almost);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(const Offset(20, 20));
    await _wait(tester, clock, almost);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await _wait(tester, clock, almost);

    expect(_status(container), AppLockStatus.unlocked);
    await mouse.removePointer();
  });

  testWidgets('locks on return after 30 minutes in the background', (
    tester,
  ) async {
    final clock = _Clock();
    final container = await _pump(tester, clock);

    _send(tester, _away);
    // A suspended app runs no timers; only the clock moves on.
    clock.time = clock.time.add(const Duration(minutes: 31));
    _send(tester, _back);

    expect(_status(container), AppLockStatus.locked);
  });

  testWidgets('the first touch after a long break locks', (tester) async {
    final clock = _Clock();
    final container = await _pump(tester, clock);

    clock.time = clock.time.add(const Duration(minutes: 31));
    await tester.tap(find.text('home'));

    expect(_status(container), AppLockStatus.locked);
  });

  testWidgets('locks when the device reports sleep', (tester) async {
    final container = await _pump(tester, _Clock());

    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      appLockDeviceChannel.name,
      appLockDeviceChannel.codec.encodeMethodCall(
        const MethodCall('deviceSlept'),
      ),
      (_) {},
    );

    expect(_status(container), AppLockStatus.locked);
  });

  testWidgets('Windows locks after an unreported suspend', (tester) async {
    final clock = _Clock();
    final container = await _pump(tester, clock, os: OperatingSystem.windows);

    clock.time = clock.time.add(const Duration(minutes: 5));
    await tester.pump(const Duration(seconds: 15));

    expect(_status(container), AppLockStatus.locked);
  });
}
