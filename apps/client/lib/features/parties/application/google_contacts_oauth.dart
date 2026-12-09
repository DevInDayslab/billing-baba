import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:billing_baba/core/config/app_config.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

/// Google OAuth 2.0 with PKCE for People API (contacts.readonly).
abstract final class GoogleContactsOAuth {
  static const _authEndpoint = 'https://accounts.google.com/o/oauth2/v2/auth';
  static const _tokenEndpoint = 'https://oauth2.googleapis.com/token';
  static const _scope = 'https://www.googleapis.com/auth/contacts.readonly';

  /// Loopback redirect — register in Google Cloud OAuth client (Desktop).
  static const redirectUri = 'http://127.0.0.1:8400/';

  static Future<String> signInAndGetAccessToken({
    GoogleSignInCancelToken? cancelToken,
  }) async {
    final clientId = AppConfig.googleOAuthClientId;
    if (clientId == null || clientId.isEmpty) {
      throw GoogleContactsImportException(
        'Google sign-in is not configured. Add GOOGLE_OAUTH_CLIENT_ID to .env.',
      );
    }

    final verifier = _generateCodeVerifier();
    final challenge = _codeChallengeS256(verifier);
    final state = _generateCodeVerifier();

    final authUri = Uri.parse(_authEndpoint).replace(
      queryParameters: {
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': _scope,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
        'access_type': 'offline',
        'prompt': 'consent',
      },
    );

    final responseUri = await _authorizeViaLoopback(authUri, cancelToken);
    if (responseUri.queryParameters['state'] != state) {
      throw GoogleContactsImportException(
        'Sign-in failed: invalid OAuth state.',
      );
    }

    final error = responseUri.queryParameters['error'];
    if (error != null && error.isNotEmpty) {
      final description = responseUri.queryParameters['error_description'];
      throw GoogleContactsImportException(
        description?.isNotEmpty == true ? description! : error,
      );
    }

    final code = responseUri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      throw GoogleContactsImportException(
        'Sign-in failed: no authorization code returned.',
      );
    }

    return _exchangeCodeForAccessToken(
      clientId: clientId,
      code: code,
      codeVerifier: verifier,
    );
  }

  /// Opens [authUri] in the system browser and waits for Google to redirect
  /// back to the loopback [redirectUri]. Works on macOS, Windows and Linux.
  static Future<Uri> _authorizeViaLoopback(
    Uri authUri,
    GoogleSignInCancelToken? cancelToken,
  ) async {
    final HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8400);
    } on SocketException {
      throw GoogleContactsImportException(
        'Port 8400 is in use. Close the other app using it and try again.',
      );
    }
    cancelToken?._onCancel = () => server.close(force: true);
    try {
      final launched = await launchUrl(
        authUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw GoogleContactsImportException('Could not open the browser.');
      }
      await for (final request in server.timeout(const Duration(minutes: 5))) {
        if (request.uri.path != '/') {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          continue;
        }
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.html
          ..write(
            '<html><body style="font-family:sans-serif;text-align:center;padding-top:80px">'
            '<h2>Billing Baba</h2>'
            '<p>Sign-in complete. You can close this tab and return to the app.</p>'
            '</body></html>',
          );
        await request.response.close();
        return request.uri;
      }
      throw GoogleContactsImportException(
        'Google sign-in was cancelled.',
        cancelled: true,
      );
    } on TimeoutException {
      throw GoogleContactsImportException('Google sign-in timed out.');
    } finally {
      await server.close(force: true);
    }
  }

  static Future<String> _exchangeCodeForAccessToken({
    required String clientId,
    required String code,
    required String codeVerifier,
  }) async {
    final response = await http.post(
      Uri.parse(_tokenEndpoint),
      headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'client_id': clientId,
        if (AppConfig.googleOAuthClientSecret != null)
          'client_secret': AppConfig.googleOAuthClientSecret!,
        'code': code,
        'code_verifier': codeVerifier,
        'grant_type': 'authorization_code',
        'redirect_uri': redirectUri,
      },
    );

    if (response.statusCode != 200) {
      var detail = '';
      try {
        final err = jsonDecode(response.body) as Map<String, dynamic>;
        detail = ': ${err['error_description'] ?? err['error']}';
      } on Object {
        // Non-JSON error body.
      }
      throw GoogleContactsImportException(
        'Could not complete Google sign-in (${response.statusCode})$detail',
      );
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final token = body['access_token'] as String?;
    if (token == null || token.isEmpty) {
      throw GoogleContactsImportException(
        'Google sign-in did not return an access token.',
      );
    }
    return token;
  }

  static String _generateCodeVerifier() {
    final random = Random.secure();
    final values = List<int>.generate(32, (index) => random.nextInt(256));
    return base64UrlEncode(values).replaceAll('=', '');
  }

  static String _codeChallengeS256(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }
}

class GoogleContactsImportException implements Exception {
  GoogleContactsImportException(this.message, {this.cancelled = false});

  final String message;

  /// True when the user cancelled sign-in (no error should be shown).
  final bool cancelled;

  @override
  String toString() => message;
}

/// Lets the UI abort a pending Google sign-in (e.g. browser window closed).
class GoogleSignInCancelToken {
  Future<void> Function()? _onCancel;
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() {
    _cancelled = true;
    final callback = _onCancel;
    if (callback != null) unawaited(callback());
  }
}
