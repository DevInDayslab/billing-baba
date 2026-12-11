import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/logging/logging_service.dart';
import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:billing_baba/core/network/interceptors.dart';
import 'package:billing_baba/core/network/pinned_api_http_client.dart';
import 'package:billing_baba/features/auth/models/account_profile.dart';
import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/utils/auth_debug_logger.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class AuthRepository {
  AuthRepository({Dio? dio}) : _dio = dio ?? _createDio();

  final Dio _dio;

  static Dio _createDio() {
    final baseUrl = AppConfig.apiBaseUrl;
    LoggingService.instance.info('AuthRepository Dio baseUrl=$baseUrl');
    return Dio(
        BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
          headers: {'Content-Type': 'application/json'},
        ),
      )
      ..httpClientAdapter = createBypassSslHttpClientAdapter()
      ..interceptors.addAll([
        ...buildInterceptors(),
      ]);
  }

  static const _healthCheckTimeout = Duration(seconds: 5);

  /// Lightweight reachability check before backend login.
  Future<bool> checkHealth() async {
    final url = '${AppConfig.apiBaseUrl}${ApiEndpoints.health}';
    AuthDebugLogger.log('checkHealth → GET $url');

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.health,
        options: Options(
          sendTimeout: _healthCheckTimeout,
          receiveTimeout: _healthCheckTimeout,
        ),
      );

      final data = response.data?['data'] as Map<String, dynamic>?;
      final healthy =
          response.statusCode == 200 && data?['status']?.toString() == 'ok';

      AuthDebugLogger.log(
        'checkHealth ← status=${response.statusCode} healthy=$healthy '
        'data.status=${data?['status']}',
      );

      if (!healthy && AppConfig.authDebugLogging) {
        debugPrint('[AUTH] checkHealth unexpected body: ${response.data}');
      }

      return healthy;
    } on DioException catch (e, st) {
      AuthDebugLogger.log(
        'checkHealth ✗ ${e.type} status=${e.response?.statusCode} '
        'message=${e.message}',
      );
      if (AppConfig.authDebugLogging) {
        debugPrint('[AUTH] checkHealth stackTrace:\n$st');
      }
      return false;
    }
  }

  Future<AuthSession> login({
    required String msg91AccessToken,
    required String phone,
    bool rememberFor30Days = false,
    String? deviceId,
  }) async {
    const path = '${ApiEndpoints.auth}/login';
    final normalizedPhone = _normalizePhoneForApi(phone);
    final body = <String, dynamic>{
      'access_token': msg91AccessToken,
      'phone': normalizedPhone,
      'remember_for_30_days': rememberFor30Days,
    };
    if (deviceId != null && deviceId.isNotEmpty) {
      body['device_id'] = deviceId;
    }

    AuthDebugLogger.log('login → POST ${AppConfig.apiBaseUrl}$path');
    AuthDebugLogger.log(
      'login body: phone=$normalizedPhone '
      'access_token=${AuthDebugLogger.maskToken(msg91AccessToken)}',
    );

    try {
      AuthDebugLogger.log('login dio.post starting');
      final response = await _dio.post<Map<String, dynamic>>(path, data: body);
      AuthDebugLogger.log(
        'login dio.post response status=${response.statusCode}',
      );
      return _parseSession(response.data);
    } on DioException catch (e, st) {
      AuthDebugLogger.log(
        'login ✗ ${e.type} status=${e.response?.statusCode} message=${e.message}',
      );
      if (AppConfig.authDebugLogging) {
        debugPrint('[AUTH] login stackTrace:\n$st');
      }
      rethrow;
    }
  }

  String _normalizePhoneForApi(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      return digits.substring(2);
    }
    return digits;
  }

  Future<AuthSession> loginWithDeviceTrust({
    required String phone,
    required String deviceId,
    required String deviceTrustToken,
  }) async {
    const path = '${ApiEndpoints.auth}/login-with-device-trust';
    final normalizedPhone = _normalizePhoneForApi(phone);
    final body = {
      'phone': normalizedPhone,
      'device_id': deviceId,
      'device_trust_token': deviceTrustToken,
    };

    AuthDebugLogger.log(
      'loginWithDeviceTrust → POST ${AppConfig.apiBaseUrl}$path',
    );

    try {
      final response = await _dio.post<Map<String, dynamic>>(path, data: body);
      return _parseSession(response.data);
    } on DioException catch (e, st) {
      AuthDebugLogger.log(
        'loginWithDeviceTrust ✗ ${e.type} status=${e.response?.statusCode} '
        'message=${e.message}',
      );
      if (AppConfig.authDebugLogging) {
        debugPrint('[AUTH] loginWithDeviceTrust stackTrace:\n$st');
      }
      rethrow;
    }
  }

  /// App Review access. The API only honours this for its configured reviewer
  /// phone/OTP pair and answers 404/401 for everyone else.
  Future<AuthSession> reviewLogin({
    required String phone,
    required String otp,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '${ApiEndpoints.auth}/review-login',
      data: {'phone': phone, 'otp': otp},
      options: Options(
        sendTimeout: const Duration(seconds: 120),
        receiveTimeout: const Duration(seconds: 120),
      ),
    );
    return _parseSession(response.data);
  }

  /// Whether [phone] is the App Review number (the API answers 404 when the
  /// reviewer login is not configured).
  Future<bool> isReviewPhone(String phone) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '${ApiEndpoints.auth}/review-login/check',
      data: {'phone': phone},
      options: Options(
        sendTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
      ),
    );
    final data = response.data?['data'];
    return data is Map && data['reviewer'] == true;
  }

  Future<AuthSession> devLogin() async {
    const path = '${ApiEndpoints.auth}/dev-login';
    AuthDebugLogger.log('devLogin → POST ${AppConfig.apiBaseUrl}$path');

    try {
      AuthDebugLogger.log('devLogin dio.post starting');
      // First empty-catalog login may seed ~50 demo products server-side.
      final response = await _dio.post<Map<String, dynamic>>(
        path,
        data: const <String, dynamic>{},
        options: Options(
          sendTimeout: const Duration(seconds: 120),
          receiveTimeout: const Duration(seconds: 120),
        ),
      );
      AuthDebugLogger.log(
        'devLogin dio.post response status=${response.statusCode}',
      );
      return _parseSession(response.data);
    } on DioException catch (e, st) {
      AuthDebugLogger.log(
        'devLogin ✗ ${e.type} status=${e.response?.statusCode} '
        'message=${e.message}',
      );
      if (AppConfig.authDebugLogging) {
        debugPrint('[AUTH] devLogin stackTrace:\n$st');
      }
      rethrow;
    }
  }

  Future<AuthSession> refresh({
    required String refreshToken,
    String? businessId,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '${ApiEndpoints.auth}/refresh',
      data: {
        'refresh_token': refreshToken,
        'business_id': ?businessId,
      },
    );
    return _parseSession(response.data);
  }

  Future<void> logout({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _dio.post<void>(
      '${ApiEndpoints.auth}/logout',
      data: {'refresh_token': refreshToken},
      options: Options(
        headers: {'Authorization': 'Bearer $accessToken'},
      ),
    );
  }

  /// Cancels the account's pending deletion with a session signed in after
  /// the deletion was requested (that sign-in already proved ownership).
  Future<void> cancelAccountDeletion({required String accessToken}) async {
    await _dio.post<void>(
      '${ApiEndpoints.auth}/me/cancel-deletion',
      options: Options(
        headers: {'Authorization': 'Bearer $accessToken'},
      ),
    );
  }

  Future<MeResponse> me(String accessToken) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '${ApiEndpoints.auth}/me',
      options: Options(
        headers: {'Authorization': 'Bearer $accessToken'},
      ),
    );
    final data = response.data?['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw DioException(
        requestOptions: response.requestOptions,
        message: 'Invalid me response',
      );
    }
    return MeResponse.fromJson(data);
  }

  Future<AccountProfile> updateAccountContact({
    required String accessToken,
    required String email,
    required String phone,
  }) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '${ApiEndpoints.auth}/me/contact',
      data: {
        'email': email.trim(),
        'phone': _normalizePhoneForApi(phone),
      },
      options: Options(
        headers: {'Authorization': 'Bearer $accessToken'},
      ),
    );
    final data = response.data?['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw DioException(
        requestOptions: response.requestOptions,
        message: 'Invalid update contact response',
      );
    }
    return AccountProfile.fromJson(data);
  }

  AuthSession _parseSession(Map<String, dynamic>? body) {
    final data = body?['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw DioException(
        requestOptions: RequestOptions(path: ApiEndpoints.auth),
        message: 'Invalid auth response: $body',
      );
    }
    return AuthSession.fromJson(data);
  }
}
