import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:dio/dio.dart';

/// User-facing copy for GSTIN verification (requires live API; not offline-first).
abstract final class GstinVerificationErrorMapper {
  static const requiresInternet =
      'GST verification requires an internet connection. Check your network and try again.';

  static const unavailable =
      'GST verification is temporarily unavailable. Please try again later.';

  static const rateLimited =
      'Too many verification attempts. Please wait a minute and try again.';

  static const genericFailure =
      'Unable to verify GSTIN. Please try again later.';

  static String messageFor(Object error) {
    if (error is DioException) {
      if (_isNetworkFailure(error)) {
        return requiresInternet;
      }

      final code = ApiErrorParser.errorCode(error);
      final apiMessage = ApiErrorParser.errorMessage(error);

      return switch (code) {
        'GST_VERIFY_RATE_LIMITED' => rateLimited,
        'GST_VERIFY_UNAVAILABLE' ||
        'GST_VERIFY_NOT_CONFIGURED' ||
        'GST_VERIFY_AUTH_FAILED' => _preferApiMessage(apiMessage, unavailable),
        'VALIDATION_ERROR' => _preferApiMessage(
          apiMessage,
          'Please enter a valid GSTIN.',
        ),
        _ => _preferApiMessage(apiMessage, genericFailure),
      };
    }

    return genericFailure;
  }

  static String _preferApiMessage(String? apiMessage, String fallback) {
    if (apiMessage == null || apiMessage.isEmpty) return fallback;
    return apiMessage;
  }

  static bool _isNetworkFailure(DioException error) {
    if (error.response != null) return false;
    return error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout;
  }
}
