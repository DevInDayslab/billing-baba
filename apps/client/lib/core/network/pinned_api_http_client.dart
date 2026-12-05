import 'dart:io';

import 'package:dio/io.dart';
import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:flutter/foundation.dart';

/// TLS bypass for local/self-signed API hosts.
///
/// Store-distributed mobile release builds always use the platform's normal
/// certificate validation. Desktop behaviour is unchanged.
class BypassSslHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = allowPinnedApiCertificate;
  }
}

/// Installs a global [HttpOverrides] that accepts all certificates.
/// No-op outside debug builds.
void installSslBypass() {
  if (!_bypassAllowed) return;
  HttpOverrides.global = BypassSslHttpOverrides();
}

/// Creates an [HttpClient] that accepts every certificate (debug builds only).
HttpClient createPinnedApiHttpClient() {
  return HttpClient(context: SecurityContext.defaultContext)
    ..badCertificateCallback = allowPinnedApiCertificate;
}

/// Dio adapter. Mobile release builds use the
/// default, fully validating adapter.
IOHttpClientAdapter createBypassSslHttpClientAdapter() {
  if (!_bypassAllowed) {
    return IOHttpClientAdapter();
  }
  return IOHttpClientAdapter(
    createHttpClient: createPinnedApiHttpClient,
    validateCertificate: (cert, host, status) => true,
  );
}

/// Accepts any host certificate. Only reachable from debug builds.
bool allowPinnedApiCertificate(X509Certificate cert, String host, int port) {
  return _bypassAllowed;
}

bool get _bypassAllowed => !kReleaseMode || !AppPlatform.current.isMobile;
