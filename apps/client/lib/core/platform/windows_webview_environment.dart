import 'dart:io';

import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/logging/logging_service.dart';
import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path/path.dart' as p;

/// Shared WebView2 environment for Windows desktop (Razorpay checkout, etc.).
///
/// Installed builds under Program Files must use a user-writable data folder;
/// relying on the default WebView2 profile can break checkout in release.
class WindowsWebViewEnvironment {
  WindowsWebViewEnvironment._();

  static WebViewEnvironment? _environment;

  static WebViewEnvironment? get instance => _environment;

  static Future<void> ensureInitialized() async {
    if (!AppPlatform.current.isWindows || _environment != null) {
      return;
    }

    try {
      final runtimeVersion = await WebViewEnvironment.getAvailableVersion();
      if (runtimeVersion == null) {
        LoggingService.instance.error(
          '[WebView2] No runtime found. Install Microsoft Edge WebView2 '
          'Runtime for Razorpay checkout.',
        );
        return;
      }

      final userDataFolder = _resolveUserDataFolder();
      await Directory(userDataFolder).create(recursive: true);

      _environment = await WebViewEnvironment.create(
        settings: WebViewEnvironmentSettings(
          userDataFolder: userDataFolder,
        ),
      );

      LoggingService.instance.info(
        '[WebView2] Environment ready (runtime $runtimeVersion) at '
        '$userDataFolder',
      );
    } on Object catch (error, stack) {
      LoggingService.instance.error(
        '[WebView2] Failed to create environment',
        error,
        stack,
      );
    }
  }

  static String _resolveUserDataFolder() {
    final localAppData = Platform.environment['LOCALAPPDATA'];
    if (localAppData != null && localAppData.isNotEmpty) {
      return p.join(localAppData, AppConfig.dataDirectoryName, 'webview2');
    }
    return p.join(
      Directory.systemTemp.path,
      AppConfig.dataDirectoryName,
      'webview2',
    );
  }
}
