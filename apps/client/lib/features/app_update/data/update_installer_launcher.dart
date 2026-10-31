import 'dart:io';

import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/features/app_update/domain/install_launch_result.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

/// Inno uninstall registry key (must match [Setup] AppId in BillingBaba.iss).
const windowsBillingBabaUninstallRegistryKey =
    '{A3F8C2E1-9B4D-4F6A-8C1E-2D5E7F9A0B3C}_is1';

/// Relaunch after silent update if the installer did not already start the app.
String buildWindowsUpdateRelaunchScript() {
  final uninstallKey = windowsBillingBabaUninstallRegistryKey;
  return r"$ErrorActionPreference = 'Stop'" '\n'
      r"Start-Sleep -Milliseconds 750" '\n'
      r"if (Get-Process -Name billing_baba -ErrorAction SilentlyContinue) { exit 0 }" '\n'
      r"$regPaths = @(" '\n'
      '  "HKLM:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\'
      '$uninstallKey",\n'
      '  "HKLM:\\SOFTWARE\\WOW6432Node\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\'
      '$uninstallKey"\n'
      r")" '\n'
      r"$launchExe = $null" '\n'
      r"foreach ($regPath in $regPaths) {" '\n'
      r"  $props = Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue" '\n'
      r"  if ($null -eq $props -or -not $props.InstallLocation) { continue }" '\n'
      r"  $candidate = Join-Path $props.InstallLocation.TrimEnd('\') 'billing_baba.exe'" '\n'
      r"  if (Test-Path -LiteralPath $candidate) {" '\n'
      r"    $launchExe = $candidate" '\n'
      r"    break" '\n'
      r"  }" '\n'
      r"}" '\n'
      r"if ($null -eq $launchExe) { exit 0 }" '\n'
      r"Start-Process -FilePath 'explorer.exe' -ArgumentList $launchExe";
}

/// PowerShell script: wait for the app to exit, then run the installer elevated.
String buildWindowsUpdateApplyScript(String installerPath) {
  final escaped = installerPath.replaceAll("'", "''");
  return r"$ErrorActionPreference = 'Stop'" '\n'
      r"while (Get-Process -Name billing_baba -ErrorAction SilentlyContinue) {" '\n'
      r"  Start-Sleep -Milliseconds 500" '\n'
      r"}" '\n'
      "Start-Process -FilePath '$escaped' "
      r"-ArgumentList '/SILENT','/SUPPRESSMSGBOXES','/NORESTART','/CLOSEAPPLICATIONS' "
      r"-Verb RunAs -Wait" '\n'
      '${buildWindowsUpdateRelaunchScript()}';
}

typedef WindowsInstallerProcessRunner =
    Future<int> Function(
      String executable,
      List<String> arguments, {
      bool runInShell,
    });

/// PowerShell args for the post-exit elevated installer helper.
///
/// Must not use `-WindowStyle Hidden` — elevation from a hidden helper often
/// fails to show the UAC consent prompt on Windows.
List<String> windowsUpdateHelperPowerShellArgs(String scriptPath) => [
  '-NoProfile',
  '-ExecutionPolicy',
  'Bypass',
  '-WindowStyle',
  'Normal',
  '-File',
  scriptPath,
];

/// Spawns the helper via `cmd start` so it is not tied to the app's Windows job
/// object (a detached child of `billing_baba.exe` is killed on `exit(0)`).
List<String> windowsUpdateHelperCmdStartArgs(List<String> powerShellArgs) => [
  '/c',
  'start',
  '',
  'powershell.exe',
  ...powerShellArgs,
];

Future<InstallLaunchResult> launchUpdateInstaller(
  File installerFile, {
  WindowsInstallerProcessRunner? windowsProcessRunner,
}) async {
  if (!kIsWeb && Platform.isWindows) {
    final scriptPath = p.join(
      Directory.systemTemp.path,
      'billing_baba_apply_update.ps1',
    );
    await File(scriptPath).writeAsString(
      buildWindowsUpdateApplyScript(installerFile.path),
    );

    final psArgs = windowsUpdateHelperPowerShellArgs(scriptPath);

    if (windowsProcessRunner != null) {
      final exitCode = await windowsProcessRunner(
        'powershell.exe',
        psArgs,
        runInShell: false,
      );
      return exitCode == 0
          ? InstallLaunchResult.started
          : InstallLaunchResult.userCancelledOrFailed;
    }

    await Process.start(
      'cmd.exe',
      windowsUpdateHelperCmdStartArgs(psArgs),
      mode: ProcessStartMode.detached,
    );
    return InstallLaunchResult.started;
  }

  final uri = Uri.parse(AppConfig.websiteUrl);
  final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
  return launched
      ? InstallLaunchResult.started
      : InstallLaunchResult.userCancelledOrFailed;
}
