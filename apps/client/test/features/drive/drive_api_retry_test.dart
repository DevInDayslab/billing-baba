import 'package:billing_baba/features/drive/data/drive_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<bool> retryable({int? status, String code = 'X'}) async {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.reject(
            status == null
                ? DioException.connectionError(
                    requestOptions: options,
                    reason: 'reset',
                  )
                : DioException.badResponse(
                    statusCode: status,
                    requestOptions: options,
                    response: Response<Map<String, dynamic>>(
                      requestOptions: options,
                      statusCode: status,
                      data: {
                        'error': {'code': code, 'message': 'no'},
                      },
                    ),
                  ),
          ),
        ),
      );
    try {
      await DriveApi(dio).usage();
    } on DriveException catch (error) {
      return error.retryable;
    }
    throw StateError('expected a failure');
  }

  test('only failures that can pass next time are retryable', () async {
    expect(await retryable(), isTrue);
    expect(await retryable(status: 503), isTrue);
    expect(await retryable(status: 429), isTrue);
    expect(await retryable(status: 400, code: 'UPLOAD_FAILED'), isTrue);
    expect(await retryable(status: 400, code: 'BLOCKED_TYPE'), isFalse);
    expect(await retryable(status: 413, code: 'DRIVE_FULL'), isFalse);
  });
}
