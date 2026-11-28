import 'dart:convert';
import 'dart:math';

import 'package:billing_baba/core/config/app_config.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:http/http.dart' as http;

/// Google OAuth 2.0 with PKCE for People API (contacts.readonly).
abstract final class GoogleContactsOAuth {
  static const _authEndpoint = 'https://accounts.google.com/o/oauth2/v2/auth';
  static const _tokenEndpoint = 'https://oauth2.googleapis.com/token';
  static const _scope = 'https://www.googleapis.com/auth/contacts.readonly';

  /// Loopback redirect — register in Google Cloud OAuth client (Desktop).
  static const redirectUri = 'http://127.0.0.1:8400/';

  static Future<String> signInAndGetAccessToken() async {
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

    final String callbackUrl;
    try {
      callbackUrl = await FlutterWebAuth2.authenticate(
        url: authUri.toString(),
        callbackUrlScheme: redirectUri,
        options: const FlutterWebAuth2Options(useWebview: false),
      );
    } on PlatformException catch (error) {
      if (error.code == 'CANCELED') {
        throw GoogleContactsImportException('Google sign-in was cancelled.');
      }
      rethrow;
    }

    final responseUri = Uri.parse(callbackUrl);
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
        'code': code,
        'code_verifier': codeVerifier,
        'grant_type': 'authorization_code',
        'redirect_uri': redirectUri,
      },
    );

    if (response.statusCode != 200) {
      throw GoogleContactsImportException(
        'Could not complete Google sign-in (${response.statusCode}).',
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
  GoogleContactsImportException(this.message);

  final String message;

  @override
  String toString() => message;
}
