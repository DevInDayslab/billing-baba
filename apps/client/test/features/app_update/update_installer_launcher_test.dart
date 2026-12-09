@TestOn('windows')
library;

import 'dart:async';
import 'dart:io';

import 'package:billing_baba/features/app_update/data/update_installer_launcher.dart';
import 'package:billing_baba/features/app_update/domain/install_launch_result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;
  late File installer;
  late File signal;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('launcher test');
    installer = File(p.join(dir.path, 'setup.exe'));
    await installer.writeAsBytes(const [1, 2, 3]);
    signal = File(p.join(dir.path, windowsUpdateSignalFileName));
  });

  tearDown(() => dir.delete(recursive: true));

  Future<InstallLaunchResult> launch(
    WindowsInstallerStarter starter, {
    Duration readyTimeout = const Duration(seconds: 5),
  }) => launchUpdateInstaller(
    installer,
    windowsInstallerStarter: starter,
    readyTimeout: readyTimeout,
    pollInterval: const Duration(milliseconds: 5),
  );

  group('launchUpdateInstaller', () {
    test('runs the installer silently with the signal and log paths', () async {
      String? executable;
      List<String>? arguments;

      await launch((exe, args) async {
        executable = exe;
        arguments = args;
        return () async => 1;
      });

      expect(executable, installer.path);
      expect(
        arguments,
        containsAll([
          '/SILENT',
          '/SUPPRESSMSGBOXES',
          '/NORESTART',
          '/CLOSEAPPLICATIONS',
          '/UPDATESIGNAL=${signal.path}',
        ]),
      );
      expect(arguments!.any((a) => a.startsWith('/LOG=')), isTrue);
    });

    test('is started once the installer signals it is ready', () async {
      final exit = Completer<int>();

      final result = await launch((_, _) async {
        Timer(
          const Duration(milliseconds: 20),
          () => signal.writeAsStringSync('ready'),
        );
        return () => exit.future;
      });

      expect(result, InstallLaunchResult.started);
    });

    test('fails when the installer exits without signalling', () async {
      // What a declined UAC prompt looks like.
      final result = await launch(
        (_, _) async =>
            () async => 1,
      );

      expect(result, InstallLaunchResult.userCancelledOrFailed);
    });

    test('ignores a signal left over from an earlier attempt', () async {
      await signal.writeAsString('ready');

      final result = await launch(
        (_, _) async =>
            () async => 1,
      );

      expect(result, InstallLaunchResult.userCancelledOrFailed);
    });

    test('fails when the installer never becomes ready', () async {
      final result = await launch(
        (_, _) async =>
            () => Completer<int>().future,
        readyTimeout: const Duration(milliseconds: 50),
      );

      expect(result, InstallLaunchResult.userCancelledOrFailed);
    });

    test('fails when the installer cannot be started', () async {
      final result = await launch(
        (exe, _) async => throw ProcessException(exe, const [], 'blocked'),
      );

      expect(result, InstallLaunchResult.userCancelledOrFailed);
    });
  });
}
