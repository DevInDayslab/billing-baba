import 'dart:io';
import 'dart:async';

import 'package:billing_baba/features/backup/data/pending_restore.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/app.dart';
import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/database/drift_database_paths.dart';
import 'package:billing_baba/core/logging/device_info_collector.dart';
import 'package:billing_baba/core/logging/logging_service.dart';
import 'package:billing_baba/core/network/pinned_api_http_client.dart';
import 'package:billing_baba/core/network/windows_cert_injector.dart';
import 'package:billing_baba/core/platform/desktop_app_instance.dart';
import 'package:billing_baba/core/platform/desktop_window_config.dart';
import 'package:billing_baba/core/platform/windows_webview_environment.dart';
import 'package:billing_baba/core/providers/provider_retry_policy.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/session/session_scope_host.dart';
import 'package:billing_baba/features/auth/services/otp_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

Future<void> main() async {
  await runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      // Debug builds only: accepts self-signed certificates for local APIs.
      installSslBypass();
      WindowsCertInjector.injectSystemCertificates();
      GoogleFonts.config.allowRuntimeFetching = false;

      await dotenv.load();
      await AppConfig.initialize();
      await LoggingService.instance.initialize();
      // Resolve SQLite path on the UI isolate before Drift's background isolate
      // opens the DB (Documents is often blocked on Windows → CANTOPEN).
      await DriftDatabasePaths.ensureInitialized();
      // A restore chosen in Backup & Restore is applied here, before anything
      // opens the database.
      final restoreStorage = StorageService();
      await restoreStorage.init();
      await PendingRestore(
        databaseFile: File(DriftDatabasePaths.cachedPath!),
      ).applyIfPending(storage: restoreStorage);
      await WindowsWebViewEnvironment.ensureInitialized();

      AppConfig.logStartupConfig();

      _installCrashHandlers();

      final widgetId =
          dotenv.env['MSG91_WIDGET_ID'] ?? dotenv.env['MSG91_MOBILE_WIDGET_ID'];
      final widgetAuthToken =
          dotenv.env['MSG91_WIDGET_AUTH_TOKEN'] ??
          dotenv.env['MSG91_MOBILE_WIDGET_TOKEN'] ??
          dotenv.env['MSG91_AUTH_TOKEN'];
      if (widgetId != null &&
          widgetId.isNotEmpty &&
          widgetAuthToken != null &&
          widgetAuthToken.isNotEmpty) {
        final otpService = OtpService();
        if (otpService.isSdkSupported) {
          OtpService.initializeWidget(
            widgetId: widgetId,
            authToken: widgetAuthToken,
          );
        } else {
          LoggingService.instance.warn(
            'MSG91 OTP widget skipped — unsupported platform',
          );
        }
      } else {
        LoggingService.instance.warn(
          'MSG91 OTP widget not initialized — set MSG91_WIDGET_ID and '
          'MSG91_WIDGET_AUTH_TOKEN in .env',
        );
      }

      final container = await _createSessionContainer();

      await configureDesktopWindow();
      await DesktopAppInstance.register();

      runApp(
        SessionScopeHost(
          initialContainer: container,
          createContainer: _createSessionContainer,
          child: const BillingBabaApp(),
        ),
      );
      unawaited(_logStartupDiagnostics());
    },
    (error, stack) {
      LoggingService.instance.error('Uncaught zone error', error, stack);
    },
  );
}

/// Fresh in-memory state for one signed-in session.
Future<ProviderContainer> _createSessionContainer() async {
  final container = ProviderContainer(retry: noAutomaticProviderRetry);
  await container.read(storageServiceProvider.future);
  return container;
}

Future<void> _logStartupDiagnostics() async {
  if (!AppConfig.fileLoggingEnabled && !AppConfig.consoleVerbose) return;

  try {
    final deviceInfo = await DeviceInfoCollector.collect();
    await LoggingService.instance.logStartupBanner(
      configLines: [
        'Version: ${deviceInfo.buildVersion.split('+').first}',
        ...AppConfig.startupConfigLines(),
      ],
      deviceLines: deviceInfo.toLogLines(),
    );
  } on Object catch (e, st) {
    LoggingService.instance.error('Startup diagnostics failed', e, st);
  }
}

void _installCrashHandlers() {
  FlutterError.onError = (details) {
    LoggingService.instance.error(
      'FlutterError: ${details.exceptionAsString()}',
      details.exception,
      details.stack,
    );
    FlutterError.presentError(details);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    LoggingService.instance.error('Uncaught exception', error, stack);
    return true;
  };
}
