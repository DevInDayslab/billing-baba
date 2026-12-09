import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/features/referral/domain/referral_overview.dart';
import 'package:dio/dio.dart';

/// Thrown with a message that is safe to show to the user.
class ReferralException implements Exception {
  ReferralException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ReferralApi {
  ReferralApi(this._dio);

  final Dio _dio;

  Future<ReferralOverview> fetchOverview() async {
    return _run(() async {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.referralsMe,
      );
      return ReferralOverview.fromJson(_data(response));
    });
  }

  /// Adds a friend's code to this account. Throws [ReferralException] with
  /// the server's reason (own code, already used, too late, unknown, ...).
  Future<void> applyCode(String code) async {
    await _run(() async {
      await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.referralsApply,
        data: {'code': code},
      );
    });
  }

  Map<String, dynamic> _data(Response<Map<String, dynamic>> response) {
    final data = response.data?['data'];
    if (data is! Map<String, dynamic>) {
      throw ReferralException('Unexpected response from the server.');
    }
    return data;
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      if (ApiErrorParser.isOffline(error)) {
        throw ReferralException(
          'You are offline. Connect to the internet and try again.',
        );
      }
      final code = ApiErrorParser.errorCode(error) ?? '';
      if (code.startsWith('REFERRAL_')) {
        throw ReferralException(
          ApiErrorParser.errorMessage(error) ??
              'This referral code cannot be used.',
        );
      }
      throw ReferralException(ApiErrorParser.userFacingMessage(error));
    }
  }
}
