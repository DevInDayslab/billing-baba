import 'dart:async';
import 'dart:io';

import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/logging/logging_service.dart';
import 'package:billing_baba/features/app_update/domain/install_launch_result.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

/// Starts the installer and completes with its exit code once it terminates.
typedef WindowsInstallerStarter =
    Future<Future<int> Function()> Function(
      String executable,
      List<String> arguments,
    );

/// Written by the installer once it is elevated and about to replace files.
/// Must match the `UPDATESIGNAL` handling in `installer/BillingBaba.iss`.
const windowsUpdateSignalFileName = 'update_ready.signal';

List<String> windowsUpdateInstallerArgs({
  required String signalPath,
  required String logPath,
}) => [
  '/SP-',
  '/SILENT',
  '/SUPPRESSMSGBOXES',
  '/NORESTART',
  '/CLOSEAPPLICATIONS',
  '/FORCECLOSEAPPLICATIONS',
  '/LOG=$logPath',
  '/UPDATESIGNAL=$signalPath',
];

/// The installer is started without elevation so that it can raise the UAC
/// prompt itself and still relaunch the app as the signed-in user.
Future<Future<int> Function()> _startInstaller(
  String executable,
  List<String> arguments,
) async {
  final process = await Process.start(executable, arguments);
  return () => process.exitCode;
}

/// Returns [InstallLaunchResult.started] only once the installer confirms it is
/// ready, which is the caller's cue to exit the app.
Future<InstallLaunchResult> launchUpdateInstaller(
  File installerFile, {
  WindowsInstallerStarter? windowsInstallerStarter,
  Duration readyTimeout = const Duration(minutes: 5),
  Duration pollInterval = const Duration(milliseconds: 250),
}) async {
  if (!kIsWeb && Platform.isWindows) {
    return _launchWindowsInstaller(
      installerFile,
      start: windowsInstallerStarter ?? _startInstaller,
      readyTimeout: readyTimeout,
      pollInterval: pollInterval,
    );
  }

  final uri = Uri.parse(AppConfig.websiteUrl);
  final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
  return launched
      ? InstallLaunchResult.started
      : InstallLaunchResult.userCancelledOrFailed;
}

Future<InstallLaunchResult> _launchWindowsInstaller(
  File installerFile, {
  required WindowsInstallerStarter start,
  required Duration readyTimeout,
  required Duration pollInterval,
}) async {
  final signal = File(
    p.join(installerFile.parent.path, windowsUpdateSignalFileName),
  );
  final logPath = p.join(
    Directory.systemTemp.path,
    'billing_baba_update.log',
  );

  try {
    if (signal.existsSync()) signal.deleteSync();

    final waitForExit = await start(
      installerFile.path,
      windowsUpdateInstallerArgs(signalPath: signal.path, logPath: logPath),
    );
    int? exitCode;
    unawaited(waitForExit().then((code) => exitCode = code));

    final elapsed = Stopwatch()..start();
    while (exitCode == null && elapsed.elapsed < readyTimeout) {
      if (signal.existsSync()) return InstallLaunchResult.started;
      await Future<void>.delayed(pollInterval);
    }
    if (signal.existsSync()) return InstallLaunchResult.started;

    LoggingService.instance.warn(
      '[UPDATE] installer did not become ready '
      '(exit code: ${exitCode ?? 'still running'}); see $logPath',
    );
  } on Object catch (e, st) {
    LoggingService.instance.error('[UPDATE] installer launch failed', e, st);
  }
  return InstallLaunchResult.userCancelledOrFailed;
}
