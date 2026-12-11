import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/network/http_logging_interceptor.dart';
import 'package:billing_baba/core/network/pinned_api_http_client.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:dio/dio.dart';

typedef TokenRefreshCallback = Future<String?> Function();
typedef AccessTokenFallback = Future<String?> Function();

class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this._storage,
    this._onRefreshToken,
    this._accessTokenFallback,
  });

  final StorageService _storage;
  final TokenRefreshCallback? _onRefreshToken;
  final AccessTokenFallback? _accessTokenFallback;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    var token = await _storage.readSecure(StorageKeys.accessToken);
    if ((token == null || token.isEmpty) && _accessTokenFallback != null) {
      token = await _accessTokenFallback.call();
    }
    // Avoid sending unauthenticated API calls that trigger parallel 401→refresh
    // storms. If access is missing but refresh exists, refresh first.
    if ((token == null || token.isEmpty) && _onRefreshToken != null) {
      final refreshToken = await _storage.readSecure(StorageKeys.refreshToken);
      if (refreshToken != null && refreshToken.isNotEmpty) {
        token = await _onRefreshToken.call();
      }
    }
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final onRefreshToken = _onRefreshToken;
    if (err.response?.statusCode != 401 ||
        onRefreshToken == null ||
        err.requestOptions.extra['retried'] == true) {
      return handler.next(err);
    }

    // The account was deleted (e.g. from another device). Record it before
    // the refresh below fails, so the sign-out that follows also wipes this
    // device's copy of the data and tells the user why.
    if (ApiErrorParser.isAccountDeleted(err)) {
      await _storage.write(StorageKeys.accountDeletedNotice, 'true');
    }

    try {
      // AuthService._withRefreshLock serializes refresh across all callers.
      final newToken = await onRefreshToken();
      if (newToken == null || newToken.isEmpty) {
        return handler.next(err);
      }

      final options = err.requestOptions;
      options.headers['Authorization'] = 'Bearer $newToken';
      options.extra['retried'] = true;
      HttpLoggingInterceptor.logRetry(options, reason: '401 token refresh');

      final dio = Dio(
        BaseOptions(
          baseUrl: options.baseUrl,
          connectTimeout: options.connectTimeout,
          receiveTimeout: options.receiveTimeout,
        ),
      )..httpClientAdapter = createBypassSslHttpClientAdapter();
      final response = await dio.fetch<dynamic>(options);
      return handler.resolve(response);
    } on Object catch (_) {
      return handler.next(err);
    }
  }
}
