import 'package:billing_baba/features/parties/application/gstin_verification_error_mapper.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GstinVerificationErrorMapper', () {
    test('maps connection failure to requires-internet copy', () {
      final message = GstinVerificationErrorMapper.messageFor(
        DioException(
          requestOptions: RequestOptions(path: '/api/v1/gstin/verify'),
          type: DioExceptionType.connectionError,
        ),
      );

      expect(message, GstinVerificationErrorMapper.requiresInternet);
    });

    test('maps GST_VERIFY_UNAVAILABLE from API envelope', () {
      final message = GstinVerificationErrorMapper.messageFor(
        DioException(
          requestOptions: RequestOptions(path: '/api/v1/gstin/verify'),
          response: Response(
            requestOptions: RequestOptions(path: '/api/v1/gstin/verify'),
            statusCode: 503,
            data: {
              'error': {
                'code': 'GST_VERIFY_UNAVAILABLE',
                'message': 'GST verification service unavailable.',
              },
            },
          ),
        ),
      );

      expect(message, 'GST verification service unavailable.');
    });

    test('maps rate limit code to friendly copy', () {
      final message = GstinVerificationErrorMapper.messageFor(
        DioException(
          requestOptions: RequestOptions(path: '/api/v1/gstin/verify'),
          response: Response(
            requestOptions: RequestOptions(path: '/api/v1/gstin/verify'),
            statusCode: 429,
            data: {
              'error': {
                'code': 'GST_VERIFY_RATE_LIMITED',
                'message': 'Too many verification requests.',
              },
            },
          ),
        ),
      );

      expect(message, GstinVerificationErrorMapper.rateLimited);
    });
  });
}
